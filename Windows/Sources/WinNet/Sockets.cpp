#include "WinNet.h"
#include <cstring>
#include <string>

#ifdef _WIN32
#include <winsock2.h>
#include <ws2tcpip.h>
#pragma comment(lib, "ws2_32.lib")
using Length = int;
static void closeSocket(WNSocket s) { closesocket(static_cast<SOCKET>(s)); }
static SOCKET raw(WNSocket s) { return static_cast<SOCKET>(s); }
static bool begin() {
    static const bool ready = [] { WSADATA data; return WSAStartup(MAKEWORD(2, 2), &data) == 0; }();
    return ready;
}
static void neverBlock(SOCKET s) { u_long mode = 1; ioctlsocket(s, FIONBIO, &mode); }
static bool shouldWait() { return WSAGetLastError() == WSAEWOULDBLOCK; }
void log(const char *what, unsigned long status, const std::string &text);
#else
#include <arpa/inet.h>
#include <cerrno>
#include <fcntl.h>
#include <netdb.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <sys/select.h>
#include <sys/socket.h>
#include <unistd.h>
using SOCKET = int;
static void log(const char *, unsigned long, const std::string &) {}
using Length = socklen_t;
static const SOCKET INVALID_SOCKET = -1;
static const int SD_SEND = SHUT_WR;
static void closeSocket(WNSocket s) { close(static_cast<int>(s)); }
static SOCKET raw(WNSocket s) { return static_cast<SOCKET>(s); }
static bool begin() { return true; }
static void neverBlock(SOCKET s) { fcntl(s, F_SETFL, fcntl(s, F_GETFL, 0) | O_NONBLOCK); }
static bool shouldWait() { return errno == EWOULDBLOCK || errno == EAGAIN || errno == EINTR; }
#endif

static void tune(SOCKET s) {
    neverBlock(s);
    int on = 1;
    // Cada jogada sai na hora, e quem sumiu sem avisar é notado.
    setsockopt(s, IPPROTO_TCP, TCP_NODELAY, reinterpret_cast<const char *>(&on), sizeof on);
    setsockopt(s, SOL_SOCKET, SO_KEEPALIVE, reinterpret_cast<const char *>(&on), sizeof on);
#ifdef SO_NOSIGPIPE
    setsockopt(s, SOL_SOCKET, SO_NOSIGPIPE, &on, sizeof on);
#endif
    int idle = 10;
#if defined(TCP_KEEPIDLE)
    setsockopt(s, IPPROTO_TCP, TCP_KEEPIDLE, reinterpret_cast<const char *>(&idle), sizeof idle);
#elif defined(TCP_KEEPALIVE)
    setsockopt(s, IPPROTO_TCP, TCP_KEEPALIVE, reinterpret_cast<const char *>(&idle), sizeof idle);
#endif
}

/// Espera um quarto de segundo. Positivo: pode seguir; 0: ainda não; negativo: a conexão não serve mais.
static int wait(SOCKET s, bool toRead) {
    fd_set set;
    FD_ZERO(&set);
    FD_SET(s, &set);
    timeval time = {0, 250000};
    return select(static_cast<int>(s) + 1, toRead ? &set : nullptr, toRead ? nullptr : &set, nullptr, &time);
}

/// Se quem chegou está na mesma rede, ou no próprio computador; nada que venha da internet.
static bool isLocal(SOCKET s, const sockaddr_in6 &other) {
    const uint8_t *b = other.sin6_addr.s6_addr;
    static const uint8_t mapped[12] = {0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0xff, 0xff};
    static const uint8_t loopback[16] = {0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1};
    if (std::memcmp(b, mapped, 12) == 0) {
        const uint8_t *v4 = b + 12;
        return v4[0] == 10 || v4[0] == 127 || (v4[0] == 172 && (v4[1] & 0xf0) == 16) || (v4[0] == 192 && v4[1] == 168) ||
               (v4[0] == 169 && v4[1] == 254);
    }
    if ((b[0] == 0xfe && (b[1] & 0xc0) == 0x80) || (b[0] & 0xfe) == 0xfc || std::memcmp(b, loopback, 16) == 0) return true;
    // Em casa, o IPv6 usa endereços que também valem na internet; os da mesma rede começam igual ao deste computador.
    sockaddr_in6 own = {};
    Length size = sizeof own;
    return getsockname(s, reinterpret_cast<sockaddr *>(&own), &size) == 0 && std::memcmp(own.sin6_addr.s6_addr, b, 8) == 0;
}

WNSocket wn_connect(const char *host, uint16_t port, int32_t milliseconds) {
    if (!begin()) return -1;
    addrinfo hints = {}, *list = nullptr;
    hints.ai_family = AF_UNSPEC;
    hints.ai_socktype = SOCK_STREAM;
    if (getaddrinfo(host, std::to_string(port).c_str(), &hints, &list) != 0) {
        log("nome não encontrado", 0, host);
        return -1;
    }
    WNSocket result = -1;
    for (addrinfo *item = list; item && result < 0; item = item->ai_next) {
        SOCKET s = socket(item->ai_family, item->ai_socktype, item->ai_protocol);
        if (s == INVALID_SOCKET) continue;
        neverBlock(s);
        connect(s, item->ai_addr, static_cast<Length>(item->ai_addrlen));
        fd_set ready, failed;
        FD_ZERO(&ready);
        FD_ZERO(&failed);
        FD_SET(s, &ready);
        FD_SET(s, &failed);
        timeval time = {milliseconds / 1000, (milliseconds % 1000) * 1000};
        int error = 0;
        Length size = sizeof error;
        if (select(static_cast<int>(s) + 1, nullptr, &ready, &failed, &time) > 0 && FD_ISSET(s, &ready) &&
            getsockopt(s, SOL_SOCKET, SO_ERROR, reinterpret_cast<char *>(&error), &size) == 0 && error == 0) {
            log("conectou", 0, host);
            tune(s);
            result = static_cast<WNSocket>(s);
        } else {
            log("não conectou", static_cast<unsigned long>(error), host);
            closeSocket(static_cast<WNSocket>(s));
        }
    }
    freeaddrinfo(list);
    return result;
}

WNSocket wn_listen(uint16_t *port) {
    if (!begin()) return -1;
    SOCKET s = socket(AF_INET6, SOCK_STREAM, IPPROTO_TCP);
    if (s == INVALID_SOCKET) return -1;
    int off = 0;
    setsockopt(s, IPPROTO_IPV6, IPV6_V6ONLY, reinterpret_cast<const char *>(&off), sizeof off);
    sockaddr_in6 address = {};
    address.sin6_family = AF_INET6;
    Length size = sizeof address;
    if (bind(s, reinterpret_cast<sockaddr *>(&address), sizeof address) != 0 || listen(s, 8) != 0 ||
        getsockname(s, reinterpret_cast<sockaddr *>(&address), &size) != 0) {
        closeSocket(static_cast<WNSocket>(s));
        return -1;
    }
    neverBlock(s);
    *port = ntohs(address.sin6_port);
    return static_cast<WNSocket>(s);
}

WNSocket wn_accept(WNSocket listener) {
    const int ready = wait(raw(listener), true);
    if (ready < 0) return -2;
    if (ready == 0) return -1;
    sockaddr_in6 other = {};
    Length size = sizeof other;
    SOCKET s = accept(raw(listener), reinterpret_cast<sockaddr *>(&other), &size);
    if (s == INVALID_SOCKET) return -1;
    if (!isLocal(s, other)) {
        log("recusado por não ser da rede", 0, "");
        closeSocket(static_cast<WNSocket>(s));
        return -1;
    }
    tune(s);
    return static_cast<WNSocket>(s);
}

int32_t wn_receive(WNSocket socket, uint8_t *buffer, int32_t capacity) {
    const int ready = wait(raw(socket), true);
    if (ready <= 0) return ready;
    const auto count = recv(raw(socket), reinterpret_cast<char *>(buffer), capacity, 0);
    if (count > 0) return static_cast<int32_t>(count);
    return count < 0 && shouldWait() ? 0 : -1;
}

int32_t wn_send(WNSocket socket, const uint8_t *data, int32_t count) {
    const int ready = wait(raw(socket), false);
    if (ready <= 0) return ready;
    const auto sent = send(raw(socket), reinterpret_cast<const char *>(data), count, 0);
    return sent >= 0 ? static_cast<int32_t>(sent) : shouldWait() ? 0 : -1;
}

void wn_finish(WNSocket socket) { shutdown(raw(socket), SD_SEND); }
void wn_close(WNSocket socket) { closeSocket(socket); }

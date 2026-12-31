#ifdef _WIN32
#include "WinNet.h"
#include <winsock2.h>
#include <windows.h>
#include <bcrypt.h>
#include <windns.h>
#include <winhttp.h>
#include <shellapi.h>
#include <cstdio>
#include <memory>
#include <mutex>
#include <string>
#include <vector>
#pragma comment(lib, "bcrypt.lib")
#pragma comment(lib, "dnsapi.lib")
#pragma comment(lib, "winhttp.lib")
#pragma comment(lib, "shell32.lib")

// MARK: Criptografia

static bool ok(NTSTATUS status) { return status >= 0; }
static PUCHAR bytes(const uint8_t *data) { return const_cast<PUCHAR>(data); }

int32_t wn_random(uint8_t *out, uint32_t count) {
    return ok(BCryptGenRandom(nullptr, out, count, BCRYPT_USE_SYSTEM_PREFERRED_RNG));
}

int32_t wn_sha256(const uint8_t *data, uint32_t count, uint8_t out[32]) {
    return ok(BCryptHash(BCRYPT_SHA256_ALG_HANDLE, nullptr, 0, bytes(data), count, out, 32));
}

int32_t wn_hmac_sha256(const uint8_t *key, uint32_t keyCount, const uint8_t *data, uint32_t count, uint8_t out[32]) {
    return ok(BCryptHash(BCRYPT_HMAC_SHA256_ALG_HANDLE, bytes(key), keyCount, bytes(data), count, out, 32));
}

int32_t wn_pbkdf2(const uint8_t *password, uint32_t passwordCount, const uint8_t *salt, uint32_t saltCount,
                  uint64_t rounds, uint8_t *out, uint32_t outCount) {
    return ok(BCryptDeriveKeyPBKDF2(BCRYPT_HMAC_SHA256_ALG_HANDLE, bytes(password), passwordCount, bytes(salt), saltCount,
                                    rounds, out, outCount, 0));
}

int32_t wn_aes_gcm(int32_t isSealing, const uint8_t *key, uint32_t keyCount, const uint8_t nonce[12],
                   const uint8_t *extra, uint32_t extraCount, const uint8_t *in, uint32_t count, uint8_t *out,
                   uint8_t tag[16]) {
    BCRYPT_KEY_HANDLE handle = nullptr;
    if (!ok(BCryptGenerateSymmetricKey(BCRYPT_AES_GCM_ALG_HANDLE, &handle, nullptr, 0, bytes(key), keyCount, 0))) return 0;
    BCRYPT_AUTHENTICATED_CIPHER_MODE_INFO info;
    BCRYPT_INIT_AUTH_MODE_INFO(info);
    info.pbNonce = bytes(nonce);
    info.cbNonce = 12;
    info.pbAuthData = bytes(extra);
    info.cbAuthData = extraCount;
    info.pbTag = tag;
    info.cbTag = 16;
    ULONG written = 0;
    NTSTATUS status = isSealing
        ? BCryptEncrypt(handle, bytes(in), count, &info, nullptr, 0, out, count, &written, 0)
        : BCryptDecrypt(handle, bytes(in), count, &info, nullptr, 0, out, count, &written, 0);
    BCryptDestroyKey(handle);
    return ok(status) && written == count;
}

// MARK: Rede local

/// Com `SOSSEGO_REDE`, conta o que o Windows respondeu.
void log(const char *what, unsigned long status, const std::string &text = "") {
    static const bool isOn = GetEnvironmentVariableW(L"SOSSEGO_REDE", nullptr, 0) > 0;
    if (!isOn) return;
    fprintf(stdout, "rede: %s, estado %lu %s\n", what, status, text.c_str());
    fflush(stdout);
}

static std::wstring wide(const std::string &text) {
    std::wstring result(MultiByteToWideChar(CP_UTF8, 0, text.data(), static_cast<int>(text.size()), nullptr, 0), L'\0');
    MultiByteToWideChar(CP_UTF8, 0, text.data(), static_cast<int>(text.size()), result.data(), static_cast<int>(result.size()));
    return result;
}

static std::string narrow(const wchar_t *text) {
    if (!text) return "";
    const int length = static_cast<int>(wcslen(text));
    std::string result(WideCharToMultiByte(CP_UTF8, 0, text, length, nullptr, 0, nullptr, nullptr), '\0');
    WideCharToMultiByte(CP_UTF8, 0, text, length, result.data(), static_cast<int>(result.size()), nullptr, nullptr);
    return result;
}

// O Windows pode responder depois de um cancelamento. Quem responde segura este estado, que só some quando ninguém
// mais o usa.
struct BrowseState {
    std::mutex lock;
    WNFound found;
    void *context;
};

struct WNBrowser {
    std::shared_ptr<BrowseState> state;
    std::shared_ptr<BrowseState> *forBrowse;
    std::wstring query;
    DNS_SERVICE_CANCEL cancel = {};
};

static void WINAPI resolved(DWORD status, PVOID context, PDNS_SERVICE_INSTANCE instance) {
    std::unique_ptr<std::shared_ptr<BrowseState>> state(static_cast<std::shared_ptr<BrowseState> *>(context));
    log("resolvida", status, instance ? narrow(instance->pszInstanceName) + " " + narrow(instance->pszHostName) : "");
    if (status != ERROR_SUCCESS || !instance) {
        if (instance) DnsServiceFreeInstance(instance);
        return;
    }
    std::string version, salt;
    bool hasVersion = false, hasSalt = false;
    for (DWORD i = 0; i < instance->dwPropertyCount; i++) {
        const std::string key = narrow(instance->keys[i]);
        if (key == "v") { version = narrow(instance->values[i]); hasVersion = true; }
        if (key == "s") { salt = narrow(instance->values[i]); hasSalt = true; }
    }
    std::string host = narrow(instance->pszHostName);
    if (instance->ip4Address) {
        const uint8_t *b = reinterpret_cast<const uint8_t *>(instance->ip4Address);
        host = std::to_string(b[0]) + "." + std::to_string(b[1]) + "." + std::to_string(b[2]) + "." + std::to_string(b[3]);
    }
    const std::string name = narrow(instance->pszInstanceName);
    log("propriedades", instance->dwPropertyCount, "v=" + version + " s=" + salt + " em " + host + ":" + std::to_string(instance->wPort));
    {
        std::lock_guard<std::mutex> guard((*state)->lock);
        if ((*state)->found)
            (*state)->found((*state)->context, name.c_str(), host.c_str(), instance->wPort,
                            hasVersion ? version.c_str() : nullptr, hasSalt ? salt.c_str() : nullptr);
    }
    DnsServiceFreeInstance(instance);
}

static void WINAPI browsed(DWORD status, PVOID context, PDNS_RECORD records) {
    auto *state = static_cast<std::shared_ptr<BrowseState> *>(context);
    log("busca", status);
    for (PDNS_RECORD record = records; record; record = record->pNext)
        log("registro do tipo", record->wType, narrow(reinterpret_cast<const wchar_t *>(record->pName)));
    if (status == ERROR_SUCCESS) {
        for (PDNS_RECORD record = records; record; record = record->pNext) {
            if (record->wType != DNS_TYPE_PTR || record->dwTtl == 0) continue;
            DNS_SERVICE_RESOLVE_REQUEST request = {};
            request.Version = DNS_QUERY_REQUEST_VERSION1;
            request.QueryName = reinterpret_cast<PWSTR>(record->Data.PTR.pNameHost);
            request.pResolveCompletionCallback = resolved;
            auto *own = new std::shared_ptr<BrowseState>(*state);
            request.pQueryContext = own;
            DNS_SERVICE_CANCEL cancel = {};
            if (DnsServiceResolve(&request, &cancel) != DNS_REQUEST_PENDING) delete own;
        }
    }
    if (records) DnsRecordListFree(records, DnsFreeRecordList);
}

WNBrowser *wn_browse(const char *service, WNFound found, void *context) {
    auto browser = std::make_unique<WNBrowser>();
    browser->state = std::make_shared<BrowseState>();
    browser->state->found = found;
    browser->state->context = context;
    // Fica vivo até o fim do programa: o Windows não diz quando fez a última chamada.
    browser->forBrowse = new std::shared_ptr<BrowseState>(browser->state);
    browser->query = wide(std::string(service) + ".local");
    DNS_SERVICE_BROWSE_REQUEST request = {};
    request.Version = DNS_QUERY_REQUEST_VERSION1;
    request.QueryName = browser->query.c_str();
    request.pBrowseCallback = browsed;
    request.pQueryContext = browser->forBrowse;
    const DNS_STATUS status = DnsServiceBrowse(&request, &browser->cancel);
    log("pedido de busca", status);
    if (status != DNS_REQUEST_PENDING) return nullptr;
    return browser.release();
}

void wn_browse_stop(WNBrowser *browser) {
    if (!browser) return;
    {
        std::lock_guard<std::mutex> guard(browser->state->lock);
        browser->state->found = nullptr;
    }
    DnsServiceBrowseCancel(&browser->cancel);
    delete browser;
}

struct AnnounceState {
    std::mutex lock;
    void (*finished)(void *, int32_t);
    void *context;
};

struct WNAnnouncement {
    std::shared_ptr<AnnounceState> state;
    PDNS_SERVICE_INSTANCE instance = nullptr;
    DNS_SERVICE_REGISTER_REQUEST request = {};
    DNS_SERVICE_CANCEL cancel = {};
};

static void WINAPI registered(DWORD status, PVOID context, PDNS_SERVICE_INSTANCE instance) {
    auto *state = static_cast<std::shared_ptr<AnnounceState> *>(context);
    log("anúncio", status, instance ? narrow(instance->pszInstanceName) : "");
    if (instance) DnsServiceFreeInstance(instance);
    std::lock_guard<std::mutex> guard((*state)->lock);
    if ((*state)->finished) (*state)->finished((*state)->context, status == ERROR_SUCCESS);
    (*state)->finished = nullptr;
}

WNAnnouncement *wn_announce(const char *service, const char *name, uint16_t port, const char *version, const char *salt,
                            void (*finished)(void *context, int32_t isAnnounced), void *context) {
    wchar_t computer[256] = {};
    DWORD size = 256;
    if (!GetComputerNameExW(ComputerNameDnsHostname, computer, &size)) return nullptr;
    const std::wstring instance = wide(std::string(name) + "." + service + ".local"), host = std::wstring(computer) + L".local";
    const std::wstring v = wide(version), s = wide(salt);
    PCWSTR keys[] = {L"v", L"s"}, values[] = {v.c_str(), s.c_str()};
    auto announcement = std::make_unique<WNAnnouncement>();
    announcement->instance = DnsServiceConstructInstance(
        instance.c_str(), host.c_str(), nullptr, nullptr, port, 0, 0, 2, keys, values);
    if (!announcement->instance) return nullptr;
    announcement->state = std::make_shared<AnnounceState>();
    announcement->state->finished = finished;
    announcement->state->context = context;
    auto &request = announcement->request;
    request.Version = DNS_QUERY_REQUEST_VERSION1;
    request.pServiceInstance = announcement->instance;
    request.pRegisterCompletionCallback = registered;
    request.pQueryContext = new std::shared_ptr<AnnounceState>(announcement->state);
    if (DnsServiceRegister(&request, &announcement->cancel) != DNS_REQUEST_PENDING) {
        DnsServiceFreeInstance(announcement->instance);
        return nullptr;
    }
    return announcement.release();
}

void wn_announce_stop(WNAnnouncement *announcement) {
    if (!announcement) return;
    {
        std::lock_guard<std::mutex> guard(announcement->state->lock);
        announcement->state->finished = nullptr;
    }
    // O pedido e o anúncio continuam em uso pelo Windows até a despedida sair; são pequenos e ficam.
    DnsServiceDeRegister(&announcement->request, nullptr);
}
// MARK: Internet

struct HttpCloser { void operator()(void *handle) const { WinHttpCloseHandle(handle); } };
using Http = std::unique_ptr<void, HttpCloser>;

int32_t wn_download(const char *address, WNChunk chunk, void *context) {
    const std::wstring url = wide(address);
    URL_COMPONENTS parts = {sizeof(parts)};
    parts.dwHostNameLength = parts.dwUrlPathLength = parts.dwExtraInfoLength = static_cast<DWORD>(-1);
    if (!WinHttpCrackUrl(url.c_str(), 0, 0, &parts)) return -1;
    const std::wstring host(parts.lpszHostName, parts.dwHostNameLength);
    // O caminho e o que vem depois do "?" são vizinhos no mesmo texto.
    const std::wstring path(parts.lpszUrlPath, parts.dwUrlPathLength + parts.dwExtraInfoLength);

    Http session(WinHttpOpen(L"Sossego", WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY, WINHTTP_NO_PROXY_NAME, WINHTTP_NO_PROXY_BYPASS, 0));
    if (!session) return -1;
    WinHttpSetTimeouts(session.get(), 15000, 15000, 20000, 20000);
    Http connection(WinHttpConnect(session.get(), host.c_str(), parts.nPort, 0));
    if (!connection) return -1;
    // Um endereço seguro nunca é desviado para um sem segurança: é o padrão do WinHTTP.
    Http request(WinHttpOpenRequest(connection.get(), L"GET", path.c_str(), nullptr, WINHTTP_NO_REFERER, WINHTTP_DEFAULT_ACCEPT_TYPES,
                                    parts.nScheme == INTERNET_SCHEME_HTTPS ? WINHTTP_FLAG_SECURE : 0));
    if (!request || !WinHttpSendRequest(request.get(), WINHTTP_NO_ADDITIONAL_HEADERS, 0, WINHTTP_NO_REQUEST_DATA, 0, 0, 0)
        || !WinHttpReceiveResponse(request.get(), nullptr)) {
        log("internet", GetLastError());
        return -1;
    }
    DWORD status = 0, size = sizeof(status);
    if (!WinHttpQueryHeaders(request.get(), WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER, WINHTTP_HEADER_NAME_BY_INDEX,
                             &status, &size, WINHTTP_NO_HEADER_INDEX)) return -1;
    if (status != 200) return static_cast<int32_t>(status);
    std::vector<uint8_t> buffer(64 * 1024);
    while (chunk(context, nullptr, 0)) {
        DWORD count = 0;
        if (!WinHttpReadData(request.get(), buffer.data(), static_cast<DWORD>(buffer.size()), &count)) return -1;
        if (count == 0) return 200;
        if (!chunk(context, buffer.data(), static_cast<int32_t>(count))) return -1;
    }
    return -1;
}

void wn_open(const char *address) { ShellExecuteW(nullptr, L"open", wide(address).c_str(), nullptr, nullptr, SW_SHOWNORMAL); }
#endif

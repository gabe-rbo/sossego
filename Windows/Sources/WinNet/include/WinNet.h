#pragma once
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

// O que as salas precisam do sistema: conexões TCP, e no Windows também as contas de criptografia e a busca na rede.
// As conexões compilam no Mac, para os testes.

// MARK: Conexões. As que esperam voltam sozinhas depois de um quarto de segundo, para quem chama poder desistir.

typedef int64_t WNSocket;  // negativo: falha

/// Tenta cada endereço que o nome tiver, por até esse tempo em cada um.
WNSocket wn_connect(const char *host, uint16_t port, int32_t milliseconds);
/// Escuta em uma porta livre, que devolve em `port`.
WNSocket wn_listen(uint16_t *port);
/// Só aceita quem está na mesma rede. -1 se ninguém chegou ainda; -2 se a escuta acabou.
WNSocket wn_accept(WNSocket listener);
/// Quantos bytes chegaram; 0 se nada chegou ainda; -1 quando a conexão acabou.
int32_t wn_receive(WNSocket socket, uint8_t *buffer, int32_t capacity);
/// Quantos bytes saíram; 0 se ainda não há espaço; -1 quando a conexão acabou.
int32_t wn_send(WNSocket socket, const uint8_t *data, int32_t count);
/// Avisa o outro lado de que não vem mais nada.
void wn_finish(WNSocket socket);
void wn_close(WNSocket socket);

#ifdef _WIN32
// MARK: Criptografia do Windows. Devolvem 1 se deu certo.

int32_t wn_random(uint8_t *out, uint32_t count);
int32_t wn_sha256(const uint8_t *data, uint32_t count, uint8_t out[32]);
int32_t wn_hmac_sha256(const uint8_t *key, uint32_t keyCount, const uint8_t *data, uint32_t count, uint8_t out[32]);
int32_t wn_pbkdf2(const uint8_t *password, uint32_t passwordCount, const uint8_t *salt, uint32_t saltCount,
                  uint64_t rounds, uint8_t *out, uint32_t outCount);
int32_t wn_aes_gcm(int32_t isSealing, const uint8_t *key, uint32_t keyCount, const uint8_t nonce[12],
                   const uint8_t *extra, uint32_t extraCount, const uint8_t *in, uint32_t count, uint8_t *out,
                   uint8_t tag[16]);

// MARK: Busca e anúncio na rede local, pelo mesmo protocolo do Bonjour.

typedef struct WNBrowser WNBrowser;
/// Chamado de outra thread para cada sala achada. `version` e `salt` podem ser nulos.
typedef void (*WNFound)(void *context, const char *name, const char *host, uint16_t port, const char *version, const char *salt);
WNBrowser *wn_browse(const char *service, WNFound found, void *context);
/// Depois de voltar, `found` não é mais chamado.
void wn_browse_stop(WNBrowser *browser);

typedef struct WNAnnouncement WNAnnouncement;
/// `finished` diz, de outra thread, se o anúncio saiu.
WNAnnouncement *wn_announce(const char *service, const char *name, uint16_t port, const char *version, const char *salt,
                            void (*finished)(void *context, int32_t isAnnounced), void *context);
void wn_announce_stop(WNAnnouncement *announcement);

// MARK: Internet, para procurar versões novas. Usa a segurança e o proxy do Windows.

/// Recebe um pedaço do arquivo; devolver 0 desiste do resto. Sem bytes, só pergunta se deve continuar.
typedef int32_t (*WNChunk)(void *context, const uint8_t *data, int32_t count);
/// Baixa o endereço e só volta no fim, então chame fora da thread principal. Devolve a resposta do servidor, como 200, ou
/// -1 se a conexão falhou ou quem recebe desistiu. Só uma resposta 200 chega a `chunk`.
int32_t wn_download(const char *address, WNChunk chunk, void *context);
/// Abre uma página no navegador da pessoa.
void wn_open(const char *address);
#endif

#ifdef __cplusplus
}
#endif

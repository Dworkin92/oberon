/* net_glue.c — TCP/UDP sockets for the SYSTEM-like builtin module Net (builtin ids 104-114).
   BSD sockets; Windows: Winsock2 (lazy WSAStartup); POSIX: sys/socket.h.
   Sockets are plain LONGINT handles (0 = invalid), like file handles. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#ifdef _WIN32
#include <winsock2.h>
#include <ws2tcpip.h>
#pragma comment(lib, "ws2_32.lib")
#else
#include <unistd.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <arpa/inet.h>
#include <netdb.h>
#include <errno.h>
#endif

#ifdef _WIN32
static int wsaInit(void) {
  static int done = 0;
  if (!done) {
    WSADATA wsa;
    if (WSAStartup(MAKEWORD(2, 2), &wsa) != 0) return 0;
    done = 1;
  }
  return 1;
}
#define CLOSE(s) closesocket(s)
#define SOCKERR SOCKET_ERROR
typedef SOCKET sock_t;
#define INVALID_S INVALID_SOCKET
#else
static int wsaInit(void) { return 1; }
#define CLOSE(s) close(s)
#define SOCKERR (-1)
typedef int sock_t;
#define INVALID_S (-1)
#endif

static sock_t mkTcp(void) {
  if (!wsaInit()) return INVALID_S;
  return socket(AF_INET, SOCK_STREAM, 0);
}
static sock_t mkUdp(void) {
  if (!wsaInit()) return INVALID_S;
  return socket(AF_INET, SOCK_DGRAM, 0);
}

/* TCP listen on port (0 = ephemeral); returns socket or 0 */
long obNetListen(int port) {
  sock_t s = mkTcp();
  if (s == INVALID_S) return 0;
  int one = 1;
  setsockopt(s, SOL_SOCKET, SO_REUSEADDR, (const char *)&one, sizeof one);
  struct sockaddr_in a;
  memset(&a, 0, sizeof a);
  a.sin_family = AF_INET;
  a.sin_addr.s_addr = htonl(INADDR_ANY);
  a.sin_port = htons((unsigned short)port);
  if (bind(s, (struct sockaddr *)&a, sizeof a) == SOCKERR || listen(s, 16) == SOCKERR) {
    CLOSE(s); return 0;
  }
  return (long)s;
}

/* accept on a listening socket (blocking); returns socket or 0 */
long obNetAccept(long ls) {
  struct sockaddr_in a;
#ifdef _WIN32
  int alen = sizeof a;
#else
  socklen_t alen = sizeof a;
#endif
  sock_t s = accept((sock_t)ls, (struct sockaddr *)&a, &alen);
  return s == INVALID_S ? 0 : (long)s;
}

/* resolve host (name or dotted IP) and TCP connect; returns socket or 0 */
long obNetConnect(const char *host, int port) {
  if (!wsaInit()) return 0;
  struct addrinfo hints, *res = NULL;
  memset(&hints, 0, sizeof hints);
  hints.ai_family = AF_INET;
  hints.ai_socktype = SOCK_STREAM;
  char ps[16];
  snprintf(ps, sizeof ps, "%d", port);
  if (getaddrinfo(host, ps, &hints, &res) != 0 || !res) return 0;
  sock_t s = socket(res->ai_family, res->ai_socktype, res->ai_protocol);
  long out = 0;
  if (s != INVALID_S && connect(s, res->ai_addr, (int)res->ai_addrlen) != SOCKERR) out = (long)s;
  else if (s != INVALID_S) CLOSE(s);
  freeaddrinfo(res);
  return out;
}

/* UDP bind on port (0 = ephemeral); returns socket or 0 */
long obNetUDPBind(int port) {
  sock_t s = mkUdp();
  if (s == INVALID_S) return 0;
  struct sockaddr_in a;
  memset(&a, 0, sizeof a);
  a.sin_family = AF_INET;
  a.sin_addr.s_addr = htonl(INADDR_ANY);
  a.sin_port = htons((unsigned short)port);
  if (bind(s, (struct sockaddr *)&a, sizeof a) == SOCKERR) { CLOSE(s); return 0; }
  return (long)s;
}

/* TCP send (may be partial); returns bytes sent or -1 */
long obNetSend(long s, const char *buf, long len) {
  long total = 0;
  while (total < len) {
#ifdef _WIN32
    long n = send((sock_t)s, buf + total, (int)(len - total), 0);
#else
    long n = send((sock_t)s, buf + total, (size_t)(len - total), MSG_NOSIGNAL);
#endif
    if (n <= 0) return total > 0 ? total : -1;
    total += n;
  }
  return total;
}

/* TCP recv; returns bytes read, 0 = peer closed, -1 = error/timeout */
long obNetRecv(long s, char *buf, long max) {
  return (long)recv((sock_t)s, buf, (int)max, 0);
}

/* UDP sendto; returns bytes sent or -1 */
long obNetSendTo(long s, const char *buf, long len, const char *host, int port) {
  struct addrinfo hints, *res = NULL;
  memset(&hints, 0, sizeof hints);
  hints.ai_family = AF_INET;
  hints.ai_socktype = SOCK_DGRAM;
  char ps[16];
  snprintf(ps, sizeof ps, "%d", port);
  if (getaddrinfo(host, ps, &hints, &res) != 0 || !res) return -1;
  long n = (long)sendto((sock_t)s, buf, (int)len, 0, res->ai_addr, (int)res->ai_addrlen);
  freeaddrinfo(res);
  return n;
}

/* UDP recvfrom; returns bytes read (>=0) or -1; fills hostBuf (numeric) and *portOut */
long obNetRecvFrom(long s, char *buf, long max, char *hostBuf, long hostCap, long *portOut) {
  struct sockaddr_in a;
#ifdef _WIN32
  int alen = sizeof a;
#else
  socklen_t alen = sizeof a;
#endif
  long n = (long)recvfrom((sock_t)s, buf, (int)max, 0, (struct sockaddr *)&a, &alen);
  if (n < 0) return -1;
  if (hostBuf && hostCap > 0) {
#ifdef _WIN32
    const char *r = inet_ntop(AF_INET, &a.sin_addr, hostBuf, (int)hostCap);
#else
    const char *r = inet_ntop(AF_INET, &a.sin_addr, hostBuf, (socklen_t)hostCap);
#endif
    if (!r) hostBuf[0] = 0;
  }
  if (portOut) *portOut = (long)ntohs(a.sin_port);
  return n;
}

void obNetClose(long s) {
  if (s) CLOSE((sock_t)s);
}

/* receive timeout in ms (SO_RCVTIMEO); returns 0 on success */
long obNetSetTimeout(long s, long ms) {
#ifdef _WIN32
  DWORD t = (DWORD)ms;
  return setsockopt((sock_t)s, SOL_SOCKET, SO_RCVTIMEO, (const char *)&t, sizeof t) == 0 ? 0 : -1;
#else
  struct timeval tv;
  tv.tv_sec = ms / 1000;
  tv.tv_usec = (ms % 1000) * 1000;
  return setsockopt((sock_t)s, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof tv) == 0 ? 0 : -1;
#endif
}

/* bound port of a socket (getsockname); 0 on error */
long obNetGetPort(long s) {
  struct sockaddr_in a;
#ifdef _WIN32
  int alen = sizeof a;
#else
  socklen_t alen = sizeof a;
#endif
  if (getsockname((sock_t)s, (struct sockaddr *)&a, &alen) == SOCKERR) return 0;
  return (long)ntohs(a.sin_port);
}

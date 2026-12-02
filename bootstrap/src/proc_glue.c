/* proc_glue.c — subprocesses: run a shell command, get its exit code,
   optionally feed its stdin and/or capture its stdout/stderr.
   Windows: CreateProcessA with temp-file redirection (no pipe deadlocks, no threads).
   POSIX:   fork + dup2 + execl("/bin/sh", "-c", cmd). Same temp-file strategy.
   Builtins 101..103 are dispatched from rt.c:callBuiltin. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#ifdef _WIN32
#include <windows.h>
#else
#include <unistd.h>
#include <fcntl.h>
#include <sys/wait.h>
#endif

/* run cmd via the shell, inherit stdio, wait, return the exit code */
long obProcRun(const char *cmd) {
#ifdef _WIN32
  return (long)system(cmd); /* Windows system() already returns the exit code */
#else
  int rc = system(cmd);
  if (rc == -1) return -1;
  if (WIFEXITED(rc)) return (long)WEXITSTATUS(rc);
  return 128 + (WIFSIGNALED(rc) ? WTERMSIG(rc) : 0);
#endif
}

/* read a whole file into buf (NUL-terminated, truncated to cap-1) */
static void readFileInto(const char *path, char *buf, long cap) {
  if (cap <= 0) { if (buf) buf[0] = 0; return; }
  FILE *f = fopen(path, "rb");
  long n = 0;
  if (f) {
    n = (long)fread(buf, 1, (size_t)(cap - 1), f);
    fclose(f);
  }
  buf[n] = 0;
}

#ifdef _WIN32
static long runIO(const char *cmd, const char *in, long inLen,
                  char *out, long outCap, char *err, long errCap) {
  char tmpIn[MAX_PATH], tmpOut[MAX_PATH], tmpErr[MAX_PATH];
  char dir[MAX_PATH];
  DWORD dl = GetTempPathA(MAX_PATH, dir);
  if (!dl) { strcpy(dir, "."); }
  GetTempFileNameA(dir, "obp", 0, tmpIn);
  GetTempFileNameA(dir, "obp", 0, tmpOut);
  GetTempFileNameA(dir, "obp", 0, tmpErr);
  /* stdin temp file */
  if (in) {
    FILE *f = fopen(tmpIn, "wb");
    if (f) { fwrite(in, 1, (size_t)inLen, f); fclose(f); }
  }
  const char *shell = getenv("COMSPEC");
  if (!shell || !shell[0]) shell = "cmd.exe";
  size_t clen = strlen(shell) + strlen(cmd) + 8;
  char *cmdline = (char *)malloc(clen);
  snprintf(cmdline, clen, "\"%s\" /c %s", shell, cmd);

  HANDLE hIn = CreateFileA(tmpIn, GENERIC_READ, 0, NULL, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, NULL);
  HANDLE hOut = CreateFileA(tmpOut, GENERIC_WRITE, 0, NULL, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, NULL);
  HANDLE hErr = CreateFileA(tmpErr, GENERIC_WRITE, 0, NULL, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, NULL);
  /* the child only sees handles marked inheritable */
  if (hIn != INVALID_HANDLE_VALUE) SetHandleInformation(hIn, HANDLE_FLAG_INHERIT, HANDLE_FLAG_INHERIT);
  if (hOut != INVALID_HANDLE_VALUE) SetHandleInformation(hOut, HANDLE_FLAG_INHERIT, HANDLE_FLAG_INHERIT);
  if (hErr != INVALID_HANDLE_VALUE) SetHandleInformation(hErr, HANDLE_FLAG_INHERIT, HANDLE_FLAG_INHERIT);

  STARTUPINFOA si;
  memset(&si, 0, sizeof si);
  si.cb = sizeof si;
  si.dwFlags = STARTF_USESTDHANDLES;
  si.hStdInput = hIn;
  si.hStdOutput = hOut;
  si.hStdError = hErr;
  PROCESS_INFORMATION pi;
  memset(&pi, 0, sizeof pi);
  long rc = -1;
  if (CreateProcessA(NULL, cmdline, NULL, NULL, TRUE, 0, NULL, NULL, &si, &pi)) {
    WaitForSingleObject(pi.hProcess, INFINITE);
    DWORD code = 0;
    GetExitCodeProcess(pi.hProcess, &code);
    rc = (long)code;
    CloseHandle(pi.hProcess);
    CloseHandle(pi.hThread);
  }
  if (hIn != INVALID_HANDLE_VALUE) CloseHandle(hIn);
  if (hOut != INVALID_HANDLE_VALUE) CloseHandle(hOut);
  if (hErr != INVALID_HANDLE_VALUE) CloseHandle(hErr);
  free(cmdline);
  readFileInto(tmpOut, out, outCap);
  readFileInto(tmpErr, err, errCap);
  DeleteFileA(tmpIn);
  DeleteFileA(tmpOut);
  DeleteFileA(tmpErr);
  return rc;
}
#else /* POSIX */
static long runIO(const char *cmd, const char *in, long inLen,
                  char *out, long outCap, char *err, long errCap) {
  char tmpIn[] = "/tmp/obpinXXXXXX";
  char tmpOut[] = "/tmp/obpoutXXXXXX";
  char tmpErr[] = "/tmp/obperrXXXXXX";
  int fdIn = mkstemp(tmpIn), fdOut = mkstemp(tmpOut), fdErr = mkstemp(tmpErr);
  if (fdIn < 0 || fdOut < 0 || fdErr < 0) return -1;
  if (in && inLen > 0) { (void)!write(fdIn, in, (size_t)inLen); }
  lseek(fdIn, 0, SEEK_SET);
  long rc = -1;
  pid_t pid = fork();
  if (pid == 0) {
    dup2(fdIn, 0); dup2(fdOut, 1); dup2(fdErr, 2);
    execl("/bin/sh", "sh", "-c", cmd, (char *)NULL);
    _exit(127);
  }
  if (pid > 0) {
    int st = 0;
    waitpid(pid, &st, 0);
    if (WIFEXITED(st)) rc = WEXITSTATUS(st);
    else if (WIFSIGNALED(st)) rc = 128 + WTERMSIG(st);
  }
  close(fdIn); close(fdOut); close(fdErr);
  readFileInto(tmpOut, out, outCap);
  readFileInto(tmpErr, err, errCap);
  unlink(tmpIn); unlink(tmpOut); unlink(tmpErr);
  return rc;
}
#endif

/* run cmd; if in != NULL, feed it (inLen bytes) to the child's stdin;
   capture stdout into out[outCap] and stderr into err[errCap] (NUL-terminated);
   returns the exit code (-1 if the process could not be started) */
long obProcIO(const char *cmd, const char *in, long inLen,
              char *out, long outCap, char *err, long errCap) {
  return runIO(cmd, in, inLen, out, outCap, err, errCap);
}

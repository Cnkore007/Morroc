#include <errno.h>
#include <libgen.h>
#include <limits.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

extern char **environ;

static void ensure_parent_dir(const char *path) {
  char buf[PATH_MAX];
  snprintf(buf, sizeof(buf), "%s", path);
  char *dir = dirname(buf);
  if (!dir || dir[0] == '\0' || strcmp(dir, ".") == 0 || strcmp(dir, "/") == 0) {
    return;
  }
  char tmp[PATH_MAX];
  snprintf(tmp, sizeof(tmp), "%s", dir);
  size_t len = strlen(tmp);
  for (size_t i = 1; i < len; i++) {
    if (tmp[i] == '/') {
      tmp[i] = '\0';
      if (mkdir(tmp, 0755) != 0 && errno != EEXIST) {
        return;
      }
      tmp[i] = '/';
    }
  }
  (void)mkdir(tmp, 0755);
}

static void make_hex64(char out[65]) {
  unsigned char raw[32];
  arc4random_buf(raw, sizeof(raw));
  static const char hex[] = "0123456789abcdef";
  for (size_t i = 0; i < sizeof(raw); i++) {
    out[i * 2] = hex[(raw[i] >> 4) & 0x0f];
    out[i * 2 + 1] = hex[raw[i] & 0x0f];
  }
  out[64] = '\0';
}

static void usage(const char *prog) {
  fprintf(stderr,
          "Usage: %s [--app <binary>] [--log <player.log>] [--log-dir <dir>] "
          "[--width <w>] [--height <h>] [--fullscreen <0|1>]\n"
          "Env fallback: RO3_APP_PATH, RO3_LOG_FILE, RO3_LOG_DIR\n",
          prog);
}

int main(int argc, char **argv) {
  const char *app = getenv("RO3_APP_PATH");
  const char *log_file = getenv("RO3_LOG_FILE");
  const char *log_dir = getenv("RO3_LOG_DIR");
  const char *width = "1280";
  const char *height = "720";
  const char *fullscreen = "0";
  char log_buf[PATH_MAX];

  for (int i = 1; i < argc; i++) {
    if (strcmp(argv[i], "--app") == 0 && i + 1 < argc) {
      app = argv[++i];
    } else if (strcmp(argv[i], "--log") == 0 && i + 1 < argc) {
      log_file = argv[++i];
    } else if (strcmp(argv[i], "--log-dir") == 0 && i + 1 < argc) {
      log_dir = argv[++i];
    } else if (strcmp(argv[i], "--width") == 0 && i + 1 < argc) {
      width = argv[++i];
    } else if (strcmp(argv[i], "--height") == 0 && i + 1 < argc) {
      height = argv[++i];
    } else if (strcmp(argv[i], "--fullscreen") == 0 && i + 1 < argc) {
      fullscreen = argv[++i];
    } else if (strcmp(argv[i], "-h") == 0 || strcmp(argv[i], "--help") == 0) {
      usage(argv[0]);
      return 0;
    } else if (!app && argv[i][0] != '-') {
      app = argv[i];
    } else {
      fprintf(stderr, "[ro3launch] unknown arg: %s\n", argv[i]);
      usage(argv[0]);
      return 2;
    }
  }

  if (!app || app[0] == '\0') {
    fprintf(stderr, "[ro3launch] missing app binary path (--app or RO3_APP_PATH)\n");
    usage(argv[0]);
    return 2;
  }

  if ((!log_file || log_file[0] == '\0') && log_dir && log_dir[0] != '\0') {
    snprintf(log_buf, sizeof(log_buf), "%s/player-launch.log", log_dir);
    log_file = log_buf;
  } else if (!log_file || log_file[0] == '\0') {
    const char *home = getenv("HOME");
    if (!home || home[0] == '\0') home = ".";
    snprintf(log_buf, sizeof(log_buf), "%s/Library/Logs/MorrocClient/player-launch.log", home);
    log_file = log_buf;
  }

  ensure_parent_dir(log_file);
  if (log_dir && log_dir[0] != '\0') {
    setenv("RO3_LOG_DIR", log_dir, 1);
  } else {
    char d_buf[PATH_MAX];
    snprintf(d_buf, sizeof(d_buf), "%s", log_file);
    setenv("RO3_LOG_DIR", dirname(d_buf), 1);
  }

  int fds[2];
  if (pipe(fds) != 0) {
    perror("[ro3launch] pipe");
    return 1;
  }

  char handle[32];
  snprintf(handle, sizeof(handle), "%d", fds[0]);
  setenv("RO3_LAUNCH_PIPE_HANDLE", handle, 1);

  char *args[] = {
      (char *)app,
      "-logFile",
      (char *)log_file,
      "-stackTraceLogType",
      "Full",
      "-screen-fullscreen",
      (char *)fullscreen,
      "-screen-width",
      (char *)width,
      "-screen-height",
      (char *)height,
      NULL,
  };

  pid_t pid;
  posix_spawn_file_actions_t fa;
  posix_spawn_file_actions_init(&fa);
  posix_spawn_file_actions_addclose(&fa, fds[1]);
  int rc = posix_spawn(&pid, app, &fa, NULL, args, environ);
  posix_spawn_file_actions_destroy(&fa);
  if (rc != 0) {
    fprintf(stderr, "[ro3launch] posix_spawn failed: %s (rc=%d)\n", strerror(rc), rc);
    close(fds[0]);
    close(fds[1]);
    return 1;
  }
  close(fds[0]);

  long now = (long)time(NULL);
  char hex[65];
  make_hex64(hex);
  dprintf(fds[1], "RO3_LAUNCH_PROOF_V1\n%d\n%ld\n%ld\n%s\n", (int)pid, now, now + 25, hex);
  close(fds[1]);

  fprintf(stderr, "[ro3launch] pid=%d log=%s proof sent\n", (int)pid, log_file);
  int status = 0;
  while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {
  }
  if (WIFEXITED(status)) {
    fprintf(stderr, "[ro3launch] exit code=%d\n", WEXITSTATUS(status));
    return WEXITSTATUS(status);
  }
  if (WIFSIGNALED(status)) {
    fprintf(stderr, "[ro3launch] killed by signal=%d\n", WTERMSIG(status));
    return 128 + WTERMSIG(status);
  }
  fprintf(stderr, "[ro3launch] exit status=%d\n", status);
  return 1;
}

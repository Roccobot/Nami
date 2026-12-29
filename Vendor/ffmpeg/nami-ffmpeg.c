// The program Nami launches for the videos macOS cannot open: FFmpeg's ffmpeg and ffprobe in one
// file, so that the libraries they share are there once. scripts/build-ffmpeg.sh compiles it.
//   nami-ffmpeg ffmpeg|ffprobe <arguments>        reads `fd:`, its standard input, and writes to its
//                                                 standard output: nothing else can be reached
//   nami-ffmpeg open ffmpeg|ffprobe <arguments>   without that limit, for the Quick Look extensions:
//                                                 they are already in a sandbox, and the hardware
//                                                 encoder is a service outside the program
// FFmpeg itself is built without the means to open a file or an address by name. Either way the
// program ends when the one that launched it does.

#include <dlfcn.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/event.h>
#include <unistd.h>

int ffmpeg_main(int argc, char **argv);
int ffprobe_main(int argc, char **argv);

static void *wait_for_parent(void *queue) {
    struct kevent event;
    while (kevent((int)(intptr_t)queue, NULL, 0, &event, 1, NULL) < 1) {}
    _exit(1);
}

static void end_with_parent(void) {
    struct kevent event;
    pthread_t thread;
    pid_t parent = getppid();
    int queue = kqueue();
    EV_SET(&event, parent, EVFILT_PROC, EV_ADD, NOTE_EXIT, 0, NULL);
    if (parent == 1 || queue < 0 || kevent(queue, &event, 1, NULL, 0, NULL) < 0 || getppid() != parent
        || pthread_create(&thread, NULL, wait_for_parent, (void *)(intptr_t)queue)) {
        _exit(1);
    }
    pthread_detach(thread);
}

// What is already open stays usable; everything else is refused. macOS declares no function for
// this any longer, although sandbox-exec and the browsers rely on it: where it is missing the
// program runs without, and Tests/run_video_tools_checks.py tells.
static void close_in(void) {
    int (*init)(const char *, uint64_t, char **) = (int (*)(const char *, uint64_t, char **))dlsym(RTLD_DEFAULT, "sandbox_init");
    char *error = NULL;
    if (!init || init("(version 1)(deny default (with no-log))(allow sysctl-read)", 0, &error)) {
        fprintf(stderr, "nami-ffmpeg: no sandbox: %s\n", error ? error : "not available");
    }
}

int main(int argc, char **argv) {
    int open = argc > 1 && !strcmp(argv[1], "open");
    argc -= 1 + open;
    argv += 1 + open;
    if (argc < 1 || (strcmp(argv[0], "ffmpeg") && strcmp(argv[0], "ffprobe"))) {
        fprintf(stderr, "usage: nami-ffmpeg [open] ffmpeg|ffprobe <arguments>\n");
        return 2;
    }
    end_with_parent();
    if (!open) close_in();
    return strcmp(argv[0], "ffprobe") ? ffmpeg_main(argc, argv) : ffprobe_main(argc, argv);
}

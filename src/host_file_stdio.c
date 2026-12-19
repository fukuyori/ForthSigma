/* Worker-owned stdout, retaining CRT text translation without a Forth buffer. */
#include <errno.h>
#include <stdio.h>
#ifdef _WIN32
#include <stdlib.h>
#include <io.h>
#include <fcntl.h>
#endif

int sigma_write_stdout(const unsigned char *bytes, size_t length,
                       size_t *transferred, unsigned long *native_error) {
    errno = 0;
    *native_error = 0;
#ifdef _WIN32
    _set_doserrno(0);
#endif
    *transferred = fwrite(bytes, 1, length, stdout);
    int failure = *transferred == length ? 0 : (errno ? errno : EIO);
    if (fflush(stdout) != 0 && !failure) failure = errno ? errno : EIO;
#ifdef _WIN32
    if (failure) _get_doserrno(native_error);
#endif
    if (failure) clearerr(stdout);
    return failure;
}

/* Caller has drained the Forth buffer and the owned stdout worker. */
int sigma_stdout_mode(int binary) {
    if (fflush(stdout) != 0) return errno ? errno : EIO;
#ifdef _WIN32
    if (_setmode(1, binary ? _O_BINARY : _O_TEXT) == -1)
        return errno ? errno : EIO;
#else
    (void)binary;
#endif
    return 0;
}

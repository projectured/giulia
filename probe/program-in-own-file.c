// Can an executable hold its program after the end of its own file? This program writes a copy of itself with machine code behind it.
// The copy finds the code in its own file, maps it and calls it:
//
//   cc -std=c11 -D_GNU_SOURCE -O2 -o /tmp/program probe/program-in-own-file.c
//   /tmp/program /tmp/tool          # it has no code, so it writes the copy
//   /tmp/tool a b; echo $?          # 43: the code adds 40 to the number of the arguments, with the name of the program
//   strip /tmp/tool; /tmp/tool x    # `strip` removes the code, so it is the first program again, and writes the file `x`

#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>

// The last 16 bytes of the file.
typedef struct {
    int64_t offset;                     // of the code, a multiple of the size of a page
    char mark[8];
} End;

static const char MARK[8] = {'G', 'I', 'U', 'L', 'I', 'A', '0', '1'};
static const unsigned char CODE[] = {0x8d, 0x47, 0x28, 0xc3};          // lea eax, [rdi + 40]; ret

static int fail(const char *message) {
    fprintf(stderr, "%s: %s\n", message, strerror(errno));
    return 100;
}

static int write_copy(int file, int64_t size, const char *path) {
    int64_t page = sysconf(_SC_PAGESIZE), offset = (size + page - 1) / page * page;
    int copy = open(path, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0755);
    if (copy < 0) return fail("cannot make the copy");
    char bytes[4096];
    ssize_t count;
    while ((count = read(file, bytes, sizeof bytes)) > 0)
        if (write(copy, bytes, count) != count) return fail("cannot write");
    End end = {.offset = offset};
    memcpy(end.mark, MARK, sizeof MARK);
    if (count < 0 || pwrite(copy, CODE, sizeof CODE, offset) != sizeof CODE ||
        pwrite(copy, &end, sizeof end, offset + sizeof CODE) != sizeof end) return fail("cannot write");
    return 0;
}

int main(int argument_count, char **arguments) {
    int file = open("/proc/self/exe", O_RDONLY | O_CLOEXEC);
    if (file < 0) return fail("cannot open the own file");
    int64_t size = lseek(file, 0, SEEK_END);
    End end;
    if (pread(file, &end, sizeof end, size - sizeof end) != sizeof end) return fail("cannot read the own file");
    lseek(file, 0, SEEK_SET);
    if (memcmp(end.mark, MARK, sizeof MARK) != 0) return argument_count == 2 ? write_copy(file, size, arguments[1]) : 100;
    void *code = mmap(NULL, size - end.offset, PROT_READ | PROT_EXEC, MAP_PRIVATE, file, end.offset);
    if (code == MAP_FAILED) return fail("cannot map the code");
    return ((int (*)(int))code)(argument_count);
}

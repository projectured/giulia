// Keeps the start and the end of the text that a program prints, for the answer of a request. The server shows at most 10,000 bytes, so a program can print
// without end in the memory of one answer.

#include "Runtime.h"
#include <string.h>

void keep_output(KeptOutput *output, const char *bytes, int64_t size) {
    int64_t room = OUTPUT_START - output->size, rest = size;
    if (room > 0) {
        int64_t count = rest < room ? rest : room;
        memcpy(output->start + output->size, bytes, count);
        bytes += count;
        rest -= count;
    }
    output->size += size;
    // Only the last bytes of a long text stay.
    if (rest > OUTPUT_END) {
        bytes += rest - OUTPUT_END;
        rest = OUTPUT_END;
    }
    while (rest > 0) {
        int64_t place = (output->size - rest - OUTPUT_START) % OUTPUT_END;
        int64_t count = rest < OUTPUT_END - place ? rest : OUTPUT_END - place;
        memcpy(output->end + place, bytes, count);
        bytes += count;
        rest -= count;
    }
}

int64_t copy_output_end(const KeptOutput *output, char *bytes) {
    int64_t size = output->size - OUTPUT_START;
    if (size <= 0) return 0;
    if (size <= OUTPUT_END) {
        memcpy(bytes, output->end, size);
        return size;
    }
    int64_t place = size % OUTPUT_END;
    memcpy(bytes, output->end + place, OUTPUT_END - place);
    memcpy(bytes + OUTPUT_END - place, output->end, place);
    return OUTPUT_END;
}

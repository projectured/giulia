/* The bytes of the small run process inside `giulia`, from `executable_run_process` to `executable_run_process_end`. `compile.sh` links the
   small run process first, and gives its path in `EXECUTABLE_PATH`. */

    .section .rodata
    .balign 16
    .globl executable_run_process
executable_run_process:
    .incbin EXECUTABLE_PATH
    .globl executable_run_process_end
executable_run_process_end:

    .section .note.GNU-stack, "", @progbits

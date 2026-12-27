/* The bytes of `Help.txt` inside `giulia`, from `help_text` to `help_text_end`. `compile.sh` gives the path of the file in `HELP_PATH`. */

    .section .rodata
    .globl help_text
help_text:
    .incbin HELP_PATH
    .globl help_text_end
help_text_end:

    .section .note.GNU-stack, "", @progbits

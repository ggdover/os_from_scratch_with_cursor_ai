ENTRY(_start);

SECTIONS
{
  . = 0x80000;

  .text : ALIGN(16) {
    KEEP(*(.text._start))
    *(.text .text.*)
  }

  .rodata : ALIGN(16) {
    *(.rodata .rodata.*)
  }

  .data : ALIGN(16) {
    *(.data .data.*)
  }

  .bss : ALIGN(16) {
    __bss_start = .;
    *(.bss .bss.*)
    . = ALIGN(16);
    *(.bss.stack)
    *(COMMON)
    __bss_end = .;
  }

  __stack_top = __bss_end;
}


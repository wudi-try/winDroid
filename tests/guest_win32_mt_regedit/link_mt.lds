ENTRY(WinMainCRTStartup)
SECTIONS {
  . = 0x140001000;
  .text : {
    *(.text.entry)
    *(.text*)
    *(.rodata*)
  }
  . = 0x140005000;
  .data : {
    *(.data*)
    __bss_start = .;
    *(.bss*)
    *(COMMON)
    __bss_end = .;
  }
  /DISCARD/ : { *(.note*) *(.eh_frame*) *(.comment*) }
}

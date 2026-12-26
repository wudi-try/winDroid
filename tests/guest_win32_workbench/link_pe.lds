ENTRY(WorkbenchEntry)
SECTIONS {
  . = 0x140001000;
  .text : {
    *(.text.entry)
    *(.text*)
    *(.rodata*)
  }
  . = 0x140004000;
  .data : {
    *(.data*)
    *(.bss*)
    *(COMMON)
  }
  /DISCARD/ : { *(.note*) *(.eh_frame*) *(.comment*) }
}

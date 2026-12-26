ENTRY(GuiTestEntry)
SECTIONS {
  . = 0x0;
  .text : {
    *(.text.entry)
    *(.text.syscalls)
    *(.text*)
    *(.rodata*)
    *(.data*)
    *(.bss*)
  }
  /DISCARD/ : { *(.note*) *(.eh_frame*) *(.comment*) }
}

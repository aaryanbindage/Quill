/* Quill bare-metal kernel layout (x86_64).
 *
 * The kernel is loaded at 1 MiB. Everything that has bytes in the file lives in one
 * loadable segment, so the file image and the memory image line up exactly: the
 * Multiboot address kludge (used by QEMU -kernel) copies the file verbatim from
 * __load_start to __load_end and zeroes up to __bss_end. The heap starts at __heap_start
 * and grows up to the end of RAM that the loader reports.
 */
ENTRY(_start)

PHDRS
{
    image PT_LOAD FLAGS(7);    /* read | write | execute */
}

SECTIONS
{
    . = 1M;
    __load_start = .;

    .multiboot : { KEEP(*(.multiboot)) } :image
    .text : {
        *(.boot.text)
        *(.text .text.*)
    } :image
    .rodata : { *(.rodata .rodata.*) } :image
    .init_array : {
        __init_array_start = .;
        KEEP(*(SORT_BY_INIT_PRIORITY(.init_array.*) .init_array))
        KEEP(*(.ctors))
        __init_array_end = .;
    } :image
    .data : { *(.data .data.*) } :image

    __load_end = .;

    .bss (NOLOAD) : {
        *(.bss .bss.*)
        *(COMMON)
    } :image
    . = ALIGN(4096);
    __bss_end = .;
    __heap_start = .;

    /DISCARD/ : { *(.comment) *(.note*) *(.eh_frame*) *(.fini_array*) *(.dtors) }
}

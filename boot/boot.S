/*
 * Quill bare-metal boot stub (x86_64).
 *
 * Boots a Quill program as an operating-system kernel: no OS, no libc, just the CPU.
 *
 *   1. A Multiboot header lets GRUB, QEMU's -kernel, or any Multiboot loader load us.
 *      It uses the "address kludge" (flag bit 16), so loaders that refuse 64-bit ELF
 *      files (QEMU) still load the image, as a flat binary at 1 MiB.
 *   2. The loader leaves the CPU in 32-bit protected mode. _start checks for long
 *      mode, identity-maps the first 4 GiB (2 MiB pages; 4 KiB pages below 2 MiB with page
 *      0 left unmapped to catch null pointers), turns on PAE, long mode
 *      and paging, and far-jumps into 64-bit code.
 *   3. In 64-bit mode it loads data segments, turns on SSE (Quill floats use it),
 *      installs an IDT so a CPU fault prints a message instead of rebooting, and calls
 *      quill_kmain(magic, info) in rt.c, which sets up the console and the heap, runs
 *      constructors and then the program's main.
 *
 * Assembled by clang: clang --target=x86_64-unknown-none-elf -c boot.S
 */

#define MB_MAGIC     0x1BADB002
#define MB_FLAGS     ((1 << 0) | (1 << 1) | (1 << 16))   /* page-align, memory info, addresses */
#define MB_CHECKSUM  (-(MB_MAGIC + MB_FLAGS))

#define STACK_SIZE   (256 * 1024)

/* ───────────────────────── Multiboot header ───────────────────────── */
    .section .multiboot, "a"
    .align 4
mb_header:
    .long MB_MAGIC
    .long MB_FLAGS
    .long MB_CHECKSUM
    .long mb_header          /* header_addr   */
    .long __load_start       /* load_addr     */
    .long __load_end         /* load_end_addr */
    .long __bss_end          /* bss_end_addr  */
    .long _start             /* entry_addr    */

/* ───────────────────────── 32-bit entry ───────────────────────── */
    .section .boot.text, "ax"
    .code32
    .global _start
_start:
    cli
    cld
    mov     %eax, %ebp               /* keep the loader's registers while we clear .bss */
    mov     %ebx, %esi
    mov     $__load_end, %edi        /* zero .bss (page tables, stack) even if the     */
    mov     $__bss_end, %ecx         /* loader did not                                 */
    sub     %edi, %ecx
    xor     %eax, %eax
    rep stosb
    mov     %ebp, %eax
    mov     %esi, %ebx
    mov     $boot_stack_top, %esp
    mov     %eax, mb_magic           /* 0x2BADB002 when a Multiboot loader started us */
    mov     %ebx, mb_info            /* physical address of the Multiboot info block  */

    /* Long mode needs CPUID leaf 0x80000001, EDX bit 29. */
    mov     $0x80000000, %eax
    cpuid
    cmp     $0x80000001, %eax
    jb      no_long_mode
    mov     $0x80000001, %eax
    cpuid
    test    $(1 << 29), %edx
    jz      no_long_mode

    /* Page tables: PML4[0] -> PDPT, PDPT[0..3] -> four page directories of 2 MiB
     * pages, an identity map of 0..4 GiB (RAM, VGA at 0xB8000, MMIO below 4 GiB). */
    mov     $pdpt, %eax
    or      $0x3, %eax               /* present | writable */
    mov     %eax, pml4

    mov     $pd, %eax
    or      $0x3, %eax
    mov     $pdpt, %edi
    mov     $4, %ecx
1:  mov     %eax, (%edi)
    movl    $0, 4(%edi)
    add     $0x1000, %eax
    add     $8, %edi
    loop    1b

    mov     $pd, %edi
    xor     %eax, %eax               /* physical address of the current 2 MiB page */
    xor     %edx, %edx               /* its high 32 bits                           */
    mov     $2048, %ecx              /* 4 directories x 512 entries                */
2:  mov     %eax, %ebx
    or      $0x83, %ebx              /* present | writable | huge (2 MiB)          */
    mov     %ebx, (%edi)
    mov     %edx, 4(%edi)
    add     $0x200000, %eax
    adc     $0, %edx
    add     $8, %edi
    loop    2b

    /* The first 2 MiB use 4 KiB pages instead, so that page 0 can stay unmapped: a null
     * pointer then faults (and quill_cpu_fault says so) instead of reading low memory. */
    mov     $pt0, %eax
    or      $0x3, %eax
    mov     %eax, pd
    movl    $0, pd + 4
    mov     $pt0, %edi
    movl    $0, (%edi)               /* page 0: not present */
    movl    $0, 4(%edi)
    mov     $0x1003, %eax            /* page 1 onwards: present | writable */
    add     $8, %edi
    mov     $511, %ecx
8:  mov     %eax, (%edi)
    movl    $0, 4(%edi)
    add     $0x1000, %eax
    add     $8, %edi
    loop    8b

    mov     $pml4, %eax
    mov     %eax, %cr3

    mov     %cr4, %eax
    or      $(1 << 5), %eax          /* PAE */
    mov     %eax, %cr4

    mov     $0xC0000080, %ecx        /* EFER */
    rdmsr
    or      $(1 << 8), %eax          /* LME: long mode enable */
    wrmsr

    mov     %cr0, %eax
    or      $((1 << 31) | (1 << 0)), %eax   /* PG | PE */
    mov     %eax, %cr0

    lgdt    gdt_ptr
    ljmp    $0x08, $long_mode

no_long_mode:
    mov     $no_lm_msg, %esi
    mov     $0xB8000, %edi
3:  lodsb
    test    %al, %al
    jz      4f
    mov     $0x4F, %ah               /* white on red */
    stosw
    jmp     3b
4:  hlt
    jmp     4b

/* ───────────────────────── 64-bit entry ───────────────────────── */
    .code64
long_mode:
    mov     $0x10, %ax
    mov     %ax, %ds
    mov     %ax, %es
    mov     %ax, %ss
    xor     %ax, %ax
    mov     %ax, %fs
    mov     %ax, %gs
    movabs  $boot_stack_top, %rsp

    /* SSE: CR0.EM = 0, CR0.MP = 1, CR4.OSFXSR = 1, CR4.OSXMMEXCPT = 1. */
    mov     %cr0, %rax
    and     $~(1 << 2), %rax
    or      $(1 << 1), %rax
    mov     %rax, %cr0
    mov     %cr4, %rax
    or      $((1 << 9) | (1 << 10)), %rax
    mov     %rax, %cr4
    fninit

    call    idt_install

    xor     %rbp, %rbp
    mov     mb_magic(%rip), %edi
    mov     mb_info(%rip), %esi
    call    quill_kmain
5:  cli
    hlt
    jmp     5b

/* ───────────────────────── CPU exceptions ───────────────────────── */
/* One stub per vector 0..31. Vectors that push an error code keep it; the rest push 0,
 * so every frame looks the same to quill_cpu_fault(vector, error, rip). */
.macro ISR_NOERR n
isr\n:
    pushq   $0
    pushq   $\n
    jmp     isr_common
.endm
.macro ISR_ERR n
isr\n:
    pushq   $\n
    jmp     isr_common
.endm

ISR_NOERR 0
ISR_NOERR 1
ISR_NOERR 2
ISR_NOERR 3
ISR_NOERR 4
ISR_NOERR 5
ISR_NOERR 6
ISR_NOERR 7
ISR_ERR   8
ISR_NOERR 9
ISR_ERR   10
ISR_ERR   11
ISR_ERR   12
ISR_ERR   13
ISR_ERR   14
ISR_NOERR 15
ISR_NOERR 16
ISR_ERR   17
ISR_NOERR 18
ISR_NOERR 19
ISR_NOERR 20
ISR_ERR   21
ISR_NOERR 22
ISR_NOERR 23
ISR_NOERR 24
ISR_NOERR 25
ISR_NOERR 26
ISR_NOERR 27
ISR_NOERR 28
ISR_ERR   29
ISR_ERR   30
ISR_NOERR 31

isr_common:
    mov     (%rsp), %rdi             /* vector     */
    mov     8(%rsp), %rsi            /* error code */
    mov     16(%rsp), %rdx           /* faulting RIP */
    and     $~0xF, %rsp
    call    quill_cpu_fault          /* prints and halts; never returns */
6:  cli
    hlt
    jmp     6b

/* Fill the 32 IDT gates: 64-bit interrupt gates in code segment 0x08. */
idt_install:
    lea     isr_table(%rip), %rsi
    lea     idt(%rip), %rdi
    mov     $32, %ecx
7:  mov     (%rsi), %rax             /* handler address */
    mov     %ax, (%rdi)              /* offset 0..15    */
    movw    $0x08, 2(%rdi)           /* selector        */
    movw    $0x8E00, 4(%rdi)         /* present, DPL 0, interrupt gate */
    shr     $16, %rax
    mov     %ax, 6(%rdi)             /* offset 16..31   */
    shr     $16, %rax
    mov     %eax, 8(%rdi)            /* offset 32..63   */
    movl    $0, 12(%rdi)
    add     $8, %rsi
    add     $16, %rdi
    loop    7b
    lidt    idt_ptr(%rip)
    ret

/* ───────────────────────── data ───────────────────────── */
    .section .rodata
    .align 8
isr_table:
    .quad isr0, isr1, isr2, isr3, isr4, isr5, isr6, isr7
    .quad isr8, isr9, isr10, isr11, isr12, isr13, isr14, isr15
    .quad isr16, isr17, isr18, isr19, isr20, isr21, isr22, isr23
    .quad isr24, isr25, isr26, isr27, isr28, isr29, isr30, isr31

no_lm_msg:
    .asciz "Quill: this CPU has no 64-bit long mode."

    .align 16
gdt:
    .quad 0                          /* null                      */
    .quad 0x00AF9A000000FFFF         /* 0x08: 64-bit code, ring 0 */
    .quad 0x00CF92000000FFFF         /* 0x10: data, ring 0        */
gdt_end:
gdt_ptr:
    .word gdt_end - gdt - 1
    .quad gdt

idt_ptr:
    .word 32 * 16 - 1
    .quad idt

    .section .data
    .align 4
mb_magic: .long 0
mb_info:  .long 0

    .section .bss
    .align 4096
pml4:   .skip 4096
pdpt:   .skip 4096
pd:     .skip 4096 * 4
pt0:    .skip 4096
    .align 16
idt:    .skip 32 * 16
boot_stack: .skip STACK_SIZE
boot_stack_top:

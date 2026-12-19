/* SXOS1 ARM64 启动入口：QEMU -M virt -kernel 直接跳到这里，EL1，x0=DTB */
    .section .text.boot, "ax"
    .global _start
_start:
    msr     daifset, #0xF          /* 关中断 */
    ldr     x1, =__stack_top
    mov     sp, x1
    bl      kmain                  /* 不返回 */
1:  wfe
    b       1b

    .section .bss
    .align 16
__stack:
    .space 0x40000                 /* 256 KB 栈 */
__stack_top:

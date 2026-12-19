; ---------------------------------------------------------------
; PhoneOS 引导入口（Multiboot 1，由 GRUB 加载）
; GRUB 负责把屏幕切到 1024x768x32 并填好 framebuffer 信息
; ---------------------------------------------------------------
        bits 32

MB_MAGIC  equ 0x1BADB002
MB_FLAGS  equ 0x00000005          ; bit0=页对齐 bit2=要视频信息

section .multiboot
        align 4
        dd MB_MAGIC
        dd MB_FLAGS
        dd -(MB_MAGIC + MB_FLAGS)
        dd 0, 0, 0, 0, 0          ; a.out kludge 不用
        dd 0                      ; mode_type = 线性帧缓冲
        dd 1024                   ; width
        dd 768                    ; height
        dd 32                     ; depth

section .bss
        align 16
stack_bottom:
        resb 131072               ; 128K 栈
stack_top:

section .text
        global _start
        extern kmain

_start:
        cli
        mov esp, stack_top
        push ebx                  ; multiboot info 指针
        push eax                  ; magic
        call kmain

.hang:
        cli
        hlt
        jmp .hang

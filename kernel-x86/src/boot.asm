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

; GRUB 的 GDT 不能依赖，自己的平铺 GDT：0 空、0x08 代码、0x10 数据
section .data
align 8
gdt_start:
        dq 0
        dq 0x00CF9A000000FFFF      ; code  base=0 limit=4G 32bit
        dq 0x00CF92000000FFFF      ; data  base=0 limit=4G
gdt_end:
gdt_desc:
        dw gdt_end - gdt_start - 1
        dd gdt_start

section .text
        global _start
        global irq0_handler
        global irq12_handler
        global default_handler
        extern kmain
        extern timer_irq
        extern mouse_irq

_start:
        cli
        lgdt [gdt_desc]
        mov ax, 0x10
        mov ds, ax
        mov es, ax
        mov fs, ax
        mov gs, ax
        mov ss, ax
        jmp 0x08:.reload
.reload:
        mov esp, stack_top
        push ebx                  ; multiboot info 指针
        push eax                  ; magic
        call kmain

; ---- 中断桩 ----
align 4
irq0_handler:
        pusha
        call timer_irq
        popa
        iret
align 4
irq12_handler:
        pusha
        call mouse_irq
        popa
        iret
align 4
default_handler:
        iret

.hang:
        cli
        hlt
        jmp .hang

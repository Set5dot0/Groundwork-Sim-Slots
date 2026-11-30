.intel_syntax noprefix
.text
.globl paydirt_economy_hook
.type paydirt_economy_hook, @function
paydirt_economy_hook:
    /* Bevy has acquired the simulation, session, and a mutable CompanyFunds. */
    pushfq
    sub rsp, 0xc8
    mov [rsp + 0x28], rcx
    mov [rsp + 0x30], rdx
    mov [rsp + 0x38], r8
    mov [rsp + 0x40], r9
    mov [rsp + 0x48], r10
    mov [rsp + 0x50], r11
    movaps [rsp + 0x60], xmm0
    movaps [rsp + 0x70], xmm1
    movaps [rsp + 0x80], xmm2
    movaps [rsp + 0x90], xmm3
    movaps [rsp + 0xa0], xmm4
    movaps [rsp + 0xb0], xmm5

    mov rcx, [rsp + 0x108]
    mov rdx, rdi
    mov r8, [rsp + 0x118]
    mov r9d, ebp
    mov [rsp + 0x20], rsi
    call paydirt_economy_tick

    movaps xmm5, [rsp + 0xb0]
    movaps xmm4, [rsp + 0xa0]
    movaps xmm3, [rsp + 0x90]
    movaps xmm2, [rsp + 0x80]
    movaps xmm1, [rsp + 0x70]
    movaps xmm0, [rsp + 0x60]
    mov r11, [rsp + 0x50]
    mov r10, [rsp + 0x48]
    mov r9, [rsp + 0x40]
    mov r8, [rsp + 0x38]
    mov rdx, [rsp + 0x30]
    mov rcx, [rsp + 0x28]
    add rsp, 0xc8
    popfq

    movzx eax, BYTE PTR [rsi + 0x20fa]
    jmp stock_economy_resume
.size paydirt_economy_hook, .-paydirt_economy_hook
.section .note.GNU-stack,"",@progbits

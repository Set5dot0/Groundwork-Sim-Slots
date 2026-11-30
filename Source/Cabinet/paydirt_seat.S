.intel_syntax noprefix
.section .train_code,"ax",@progbits
.global paydirt_seat_hook
.hidden paydirt_seat_tick

# Site is the game-side listener update. R8 points to Simulation and RCX
# contains a checked active machine index. Preserve live volatile registers.
paydirt_seat_hook:
    pushfq
    push rax
    push rcx
    push rdx
    push r8
    push r9
    push r10
    push r11
    sub rsp, 0x80
    movdqu [rsp + 0x20], xmm0
    movdqu [rsp + 0x30], xmm1
    movdqu [rsp + 0x40], xmm2
    movdqu [rsp + 0x50], xmm3
    movdqu [rsp + 0x60], xmm4
    movdqu [rsp + 0x70], xmm5
    mov rdx, rcx
    mov rcx, r8
    call paydirt_seat_tick
    movdqu xmm0, [rsp + 0x20]
    movdqu xmm1, [rsp + 0x30]
    movdqu xmm2, [rsp + 0x40]
    movdqu xmm3, [rsp + 0x50]
    movdqu xmm4, [rsp + 0x60]
    movdqu xmm5, [rsp + 0x70]
    add rsp, 0x80
    pop r11
    pop r10
    pop r9
    pop r8
    pop rdx
    pop rcx
    pop rax
    popfq
    mov rdx, qword ptr [r8 + 0x2e48]
    jmp paydirt_seat_resume

.section .note.GNU-stack,"",@progbits

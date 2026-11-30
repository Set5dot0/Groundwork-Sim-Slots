.intel_syntax noprefix
.section .train_code,"ax",@progbits
.global paydirt_showroom_image_load
.global paydirt_showroom_image_card
.hidden paydirt_preload_card
.hidden paydirt_clone_card

.macro SAVE_VOLATILE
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
.endm

.macro RESTORE_VOLATILE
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
.endm

# Active equipment dealer uses this AssetServer to load the stock card set.
# The supplemental image is cached separately.
paydirt_showroom_image_load:
    pushfq
    cmp byte ptr [rbp + 0xa4], 0
    je .Lnative_loader
    SAVE_VOLATILE
    mov rcx, qword ptr [rbp + 0xa8]
    call paydirt_preload_card
    RESTORE_VOLATILE
.Lnative_loader:
    popfq
    mov dword ptr [r12], r15d
    mov rax, qword ptr [rsi + 0x10]
    jmp paydirt_showroom_image_load_continue

# Native lists select an Arc<Image> already cloned into the card's image bundle.
paydirt_showroom_image_card:
    pushfq
    cmp word ptr [r12 + 0x34], 0x0200
    jne .Lstock_image
    SAVE_VOLATILE
    lea rcx, [rbp + 0x6a0]
    call paydirt_clone_card
    mov edi, eax
    RESTORE_VOLATILE
    popfq
    test edi, edi
    mov edi, 0
    mov ebx, 2
    jz paydirt_showroom_image_fallback
    movzx ecx, byte ptr [rbp + 0x6a0]
    mov rax, qword ptr [rbp + 0x6a8]
    mov rdx, qword ptr [rbp + 0x6b0]
    jmp paydirt_showroom_image_apply
.Lstock_image:
    popfq
    movzx edi, byte ptr [r12 + 0x34]
    movzx ebx, byte ptr [r12 + 0x35]
    jmp paydirt_showroom_image_card_continue

.section .note.GNU-stack,"",@progbits

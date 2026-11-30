.intel_syntax noprefix
.section .train_code,"ax",@progbits
.global paydirt_player_walk
.hidden paydirt_identity_matches
.type paydirt_player_walk, @function

# Groundwork 0.1.4.8 shares the accurate collision entry across several
# native vehicles. AL is the original subtype and R15 is the full MachineState.
paydirt_player_walk:
    cmp al, 11
    jne .Lstock
    push rax
    push rcx
    sub rsp, 0x20
    mov rcx, r15
    call paydirt_identity_matches
    test eax, eax
    lea rsp, [rsp + 0x20]
    pop rcx
    pop rax
    je .Lstock

    # Only the marked cabinet takes the rectangular native path. In this
    # build XMM6 is lateral half-width and XMM7 is longitudinal half-length.
    movss xmm6, dword ptr [rip + .Lwidth]
    movss xmm7, dword ptr [rip + .Llength]
    jmp paydirt_player_walk_rectangular
.Lstock:
    cmp byte ptr [r15 + 0x604], 0
    jmp paydirt_player_walk_stock
.size paydirt_player_walk, .-paydirt_player_walk

.section .rodata,"a",@progbits
.p2align 2
.Llength: .float 0.43
.Lwidth: .float 0.54
.section .note.GNU-stack,"",@progbits

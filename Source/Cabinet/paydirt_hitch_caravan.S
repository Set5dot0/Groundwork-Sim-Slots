.intel_syntax noprefix
.section .train_code,"ax",@progbits
.global paydirt_hitch_caravan
.type paydirt_hitch_caravan, @function
# Selection is bounds-checked and stock has already required a pickup.
# This helper supplies both the caravan prompt and the attachment request.
paydirt_hitch_caravan:
    add r9, rax
    push rax
    push rcx
    sub rsp, 0x20
    mov rcx, r9
    call paydirt_identity_matches
    test eax, eax
    lea rsp, [rsp + 0x20]
    pop rcx
    pop rax
    jne paydirt_hitch_caravan_ineligible
    lea rcx, [rsp + 0x4c]
    jmp paydirt_hitch_caravan_continue
.size paydirt_hitch_caravan, . - paydirt_hitch_caravan
.section .note.GNU-stack,"",@progbits

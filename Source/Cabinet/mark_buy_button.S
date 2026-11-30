.intel_syntax noprefix
.section .train_code,"ax",@progbits
.globl paydirt_write_buy_button
.type paydirt_write_buy_button,@function
paydirt_write_buy_button:
    mov byte ptr [rbp + 0xf0], al
    pushfq
    cmp al, 0x26
    jne .Lfinish
    # BuyStoreMachine carries a two-byte product at offsets 1 and 2.
    # Its third payload byte is unused by the stock variant.
    mov byte ptr [rbp + 0xf3], 0
    cmp word ptr [rbp + 0xf1], 0x0200
    jne .Lfinish
    push r10
    lea r10, [rip + paydirt_showroom_row]
    cmp qword ptr [rbp + 0x7a8], r10
    pop r10
    jne .Lfinish
    mov byte ptr [rbp + 0xf3], 0xc7
.Lfinish:
    popfq
    jmp paydirt_buy_button_resume
.size paydirt_write_buy_button, . - paydirt_write_buy_button

.globl paydirt_compare_buy_button
.type paydirt_compare_buy_button,@function
paydirt_compare_buy_button:
    cmp byte ptr [rdx], 0x26
    jne .Lcompare_stock
    cmp word ptr [rdx + 1], 0x0200
    jne .Lcompare_stock
    cmp byte ptr [rcx], 0x26
    jne .Lcompare_stock
    cmp word ptr [rcx + 1], 0x0200
    jne .Lcompare_stock
    mov al, byte ptr [rdx + 3]
    cmp al, byte ptr [rcx + 3]
    je .Lcompare_stock
    # Republish when the branded button and an unmarked legacy token share
    # the otherwise identical type and product. The native copier takes 32B.
    xor eax, eax
    jmp paydirt_buy_compare_resume
.Lcompare_stock:
    call paydirt_buy_action_equal
    jmp paydirt_buy_compare_resume
.size paydirt_compare_buy_button, . - paydirt_compare_buy_button
.section .note.GNU-stack,"",@progbits

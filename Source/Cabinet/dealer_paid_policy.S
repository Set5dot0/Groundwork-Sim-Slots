/*
 * Optional paid action policy for the isolated 0.1.4.7 proving ground.
 * The separate showroom module owns descriptor storage and stamps 0xC7 on
 * byte 3 of its actual BuyStoreMachine action. Only this action can buy
 * the additional row. Native balance and delivery validation run normally.
 */
.intel_syntax noprefix
.text

.globl paydirt_paid_descriptor
.type paydirt_paid_descriptor,@function
paydirt_paid_descriptor:
    cmp cl, 0
    jne .Lstock_descriptor
    cmp dl, 2
    jne .Lstock_descriptor
    /* Permit only the live buy and the three selected-row UI consumers. */
    lea r11, [rip + stock_paid_descriptor_return]
    cmp qword ptr [rsp], r11
    je paydirt_showroom_descriptor
    lea r11, [rip + stock_selected_catalog_return]
    cmp qword ptr [rsp], r11
    je paydirt_showroom_descriptor
    lea r11, [rip + stock_card_text_return]
    cmp qword ptr [rsp], r11
    je paydirt_showroom_descriptor
    lea r11, [rip + stock_selected_description_return]
    cmp qword ptr [rsp], r11
    je paydirt_showroom_descriptor
.Lstock_descriptor:
    cmp cl, 0x15
    ja stock_descriptor_reject
    jmp stock_descriptor_resume
.size paydirt_paid_descriptor,.-paydirt_paid_descriptor

.globl paydirt_paid_buy_action
.type paydirt_paid_buy_action,@function
paydirt_paid_buy_action:
    movzx ecx, byte ptr [rax + 1]
    test cl, cl
    jnz .Lstock_buy_action
    cmp byte ptr [rax + 2], 2
    jne .Lstock_buy_action
    /* Byte 3 is owned by the appended showroom's new Buy action only. */
    cmp byte ptr [rax + 3], 0xc7
    jne stock_event_skip
.Lstock_buy_action:
    movzx eax, byte ptr [rax + 2]
    jmp stock_buy_action_resume
.size paydirt_paid_buy_action,.-paydirt_paid_buy_action

.globl paydirt_paid_validate_slot
.type paydirt_paid_validate_slot,@function
paydirt_paid_validate_slot:
    cmp byte ptr [rbp + 0x19d6], 0
    jne stock_paid_validate_slot
    cmp byte ptr [rbp + 0x19d7], 2
    jne stock_paid_validate_slot
    /* Present a native PU-44 footprint to the native slot validator. Keep
       the original transaction group and subtype in the dispatch frame. */
    sub rsp, 0x48
    mov r10, qword ptr [rdx]
    mov qword ptr [rsp + 0x20], r10
    lea r10, [rsp + 0x38]
    mov qword ptr [rsp + 0x28], r10
    mov r10, qword ptr [rdx + 0x10]
    mov qword ptr [rsp + 0x30], r10
    mov word ptr [rsp + 0x38], 0x0b00
    lea rdx, [rsp + 0x20]
    mov r8, rdx
    call stock_paid_validate_slot
    add rsp, 0x48
    ret
.size paydirt_paid_validate_slot,.-paydirt_paid_validate_slot

.globl paydirt_paid_place_marker
.type paydirt_paid_place_marker,@function
paydirt_paid_place_marker:
    cmp byte ptr [rbp + 0x19d6], 0
    jne .Lstock_place
    cmp dl, 2
    jne .Lstock_place
    /* This block is entered only after a valid paid action was recorded. */
    mov byte ptr [rdi + 0x11c8], 11
    mov byte ptr [rdi + 0x11ca], 0xc7
    jmp stock_place_marker_resume
.Lstock_place:
    mov byte ptr [rdi + 0x11ca], 0
    jmp stock_place_marker_resume
.size paydirt_paid_place_marker,.-paydirt_paid_place_marker

.globl paydirt_paid_ledger_label
.type paydirt_paid_ledger_label,@function
paydirt_paid_ledger_label:
    cmp cl, 2
    jne stock_machine_label
    /* Caller of the native purchase recorder must be the exact Buy action.
       rbp is the recorder frame and stores its return address at +0x48. */
    lea r11, [rip + stock_paid_receipt_return]
    cmp qword ptr [rbp + 0x48], r11
    jne stock_machine_label
    lea rax, [rip + .Lpaydirt_title]
    mov edx, .Lpaydirt_title_end - .Lpaydirt_title
    ret
.size paydirt_paid_ledger_label,.-paydirt_paid_ledger_label

.globl paydirt_paid_purchase_key
.type paydirt_paid_purchase_key,@function
paydirt_paid_purchase_key:
    test cl, cl
    jne stock_purchase_key
    cmp dl, 2
    jne stock_purchase_key
    lea rax, [rip + .Lpaydirt_key]
    mov edx, .Lpaydirt_key_end - .Lpaydirt_key
    ret
.size paydirt_paid_purchase_key,.-paydirt_paid_purchase_key

.section .rodata
.Lpaydirt_title:
    .ascii "Paydirt Slot Machine"
.Lpaydirt_title_end:
.Lpaydirt_key:
    .ascii "paydirt-cabinet-purchase"
.Lpaydirt_key_end:

.section .note.GNU-stack,"",@progbits

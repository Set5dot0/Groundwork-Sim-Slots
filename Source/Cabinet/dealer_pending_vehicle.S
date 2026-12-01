.intel_syntax noprefix
.section .train_code,"ax",@progbits

# The dealer only releases the paid order when its expected ID matches
# a live entity. Use the same ID formatter as the corresponding spawn.
# This call also serves stock requests. Require the inner builder return
# and outer paid-buy return before interpreting the product subtype.
.global dealer_pending_vehicle_identity
dealer_pending_vehicle_identity:
    lea r10, [rip + dealer_pending_builder_return]
    cmp qword ptr [rsp + 0x60], r10
    jne .Lnative
    lea r10, [rip + dealer_pending_paid_buy_return]
    cmp qword ptr [rsp + 0xb0], r10
    jne .Lnative
    test sil, sil
    jne .Lnative
    cmp bl, 2
    je .Lpaydirt_delivery_format
.Lnative:
    jmp paydirt_native_runtime_formatter
.Lpaydirt_delivery_format:
    mov r9, rdi
    jmp paydirt_delivery_format

.section .note.GNU-stack,"",@progbits

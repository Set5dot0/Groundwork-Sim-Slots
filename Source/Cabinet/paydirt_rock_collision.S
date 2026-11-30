.intel_syntax noprefix
.section .train_code,"ax",@progbits
.global paydirt_rock_collision

# RCX is the complete MachineState. RDX and R8 are the local rock collider
# specifications and count; R9 is the native output vector. Preserve the
# engine's normal pose transformation, shape splitting, and allocation.
paydirt_rock_collision:
    cmp byte ptr [rcx + 0x616], 11
    jne .Lnative
    cmp r8, 5
    jne .Lnative
    lea rax, [rip + paydirt_stock_rock_specs]
    cmp rdx, rax
    jne .Lnative
    push rax
    sub rsp, 0x20
    call paydirt_identity_matches
    test eax, eax
    lea rsp, [rsp + 0x20]
    pop rax
    je .Lnative

    lea rdx, [rip + .Lspecs]
    mov r8d, (.Lspecs_end - .Lspecs) / 28
.Lnative:
    jmp paydirt_native_rock_collision

    .p2align 2
.Lspecs:
    .include "paydirt_rock_boxes.inc"
.Lspecs_end:

.section .note.GNU-stack,"",@progbits

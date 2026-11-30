.intel_syntax noprefix

.section .train_code,"ax",@progbits
.global paydirt_body_pickup
.type paydirt_body_pickup, @function

# This branch is reached only for native machine kind 0x0b (PU-44).
# RAX is the machine vector base, R8 the bounded index times 0x620,
# RCX the model descriptor destination, and XMM6 the stock visual scale.
paydirt_body_pickup:
    push rax
    push rcx
    sub rsp, 0x20
    lea rcx, [rax + r8]
    call paydirt_identity_matches
    test eax, eax
    lea rsp, [rsp + 0x20]
    pop rcx
    pop rax
    je .Lstock

    lea r14, [rip + .Lmodel_path]
    mov ebx, .Lmodel_path_end - .Lmodel_path
    jmp paydirt_body_finish

.Lstock:
    # Replay the exact overwritten instruction, then the native stock case.
    mov ebx, 21
    jmp paydirt_body_stock

.size paydirt_body_pickup, . - paydirt_body_pickup

.section .rodata.paydirt_body,"a",@progbits
.p2align 3
.Lmodel_path:
    .ascii "models/map/quarry/paydirt-cabinet.glb"
.Lmodel_path_end:

.section .note.GNU-stack,"",@progbits

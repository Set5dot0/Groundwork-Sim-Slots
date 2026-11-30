.intel_syntax noprefix
.section .train_code,"ax",@progbits
.hidden paydirt_identity_matches
.global paydirt_spatial_engine_layers, paydirt_spatial_engine_retire
.type paydirt_spatial_engine_layers,@function
# RAX = start of native fleet, RCX = byte offset to the current vehicle.
# The caller has validated the fleet index. The PU-44's entire spatial
# loop list consists of OldPickupIdle and OldPickupDrive (11 and 12).
paydirt_spatial_engine_layers:
    movzx r14d, byte ptr [rax + rcx + 0x616]
    cmp r14d, 11
    jne .Lnormal_layers
    push rax
    push rcx
    lea rcx, [rax + rcx]
    sub rsp, 32
    call paydirt_identity_matches
    add rsp, 32
    test eax, eax
    pop rcx
    pop rax
    jne .Lno_engine_layers
.Lnormal_layers:
    jmp paydirt_spatial_resolve_layers
.Lno_engine_layers:
    jmp paydirt_spatial_next_machine
.size paydirt_spatial_engine_layers, . - paydirt_spatial_engine_layers

.type paydirt_spatial_engine_retire,@function
# RAX = indexed native vehicle, R9 = the existing spatial source component.
# This catches an existing pickup voice whose fleet slot was reused by a
# paydirt. Use the game's normal stale-source retirement for that entity.
paydirt_spatial_engine_retire:
    cmp dl, 11
    jne .Lnative_source
    cmp byte ptr [r9 + 13], 11
    je .Lcheck_owner
    cmp byte ptr [r9 + 13], 12
    jne .Lnative_source
.Lcheck_owner:
    push rax
    push rcx
    mov rcx, rax
    sub rsp, 32
    call paydirt_identity_matches
    add rsp, 32
    test eax, eax
    pop rcx
    pop rax
    jne .Lretire_source
.Lnative_source:
    cmp byte ptr [rax + 0x604], 1
    jmp paydirt_spatial_active_check
.Lretire_source:
    jmp paydirt_spatial_stale_source
.size paydirt_spatial_engine_retire, . - paydirt_spatial_engine_retire
.section .note.GNU-stack,"",@progbits

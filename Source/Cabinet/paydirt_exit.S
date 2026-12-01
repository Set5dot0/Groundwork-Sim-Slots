.intel_syntax noprefix
.section .train_code,"ax",@progbits
.global paydirt_exit_place
.hidden paydirt_identity_matches
.type paydirt_exit_place, @function

# Native dismount has settled the seat transition and resolved MachineState in
# RAX. Preserve the normal actions, terrain probe and angle normalization.
paydirt_exit_place:
    cmp byte ptr [rax + 0x616], 11
    jne .Lnative
    push rax
    push rcx
    sub rsp, 0x20
    mov rcx, rax
    call paydirt_identity_matches
    test eax, eax
    lea rsp, [rsp + 0x20]
    pop rcx
    pop rax
    je .Lnative

    # The cabinet front (screen and controls) is +Z. The native transform
    # rotates (lateral, forward) by XMM7+XMM8, but turns the walking view by
    # XMM7+pi/2. Offset the two angles in opposite directions so the point
    # stays in front of the cabinet and the player looks back toward it.
    xorps xmm10, xmm10
    movss xmm6, dword ptr [rip + .Ldistance]
    movss xmm7, dword ptr [rbp + 0x548]
    addss xmm7, dword ptr [rip + .Lquarter_turn]
    movss xmm8, dword ptr [rip + .Lnegative_quarter_turn]
    jmp paydirt_exit_transform

.Lnative:
    movzx eax, byte ptr [rbp + 0x5be]
    jmp paydirt_exit_dispatch

.size paydirt_exit_place, .-paydirt_exit_place

.global paydirt_exit_service
.hidden paydirt_process_exit_request
.type paydirt_exit_service, @function

# Run on the simulation command path after real input, while the
# native event vector still belongs to this command frame.
paydirt_exit_service:
    sub rsp, 0x30
    mov [rsp + 0x20], rax
    mov rcx, [rbp + 0x3290]
    mov rdx, [rbp + 0x3288]
    call paydirt_process_exit_request
    mov rax, [rsp + 0x20]
    add rsp, 0x30
    movaps xmm6, [rbp + 0x32a0]
    jmp paydirt_exit_service_resume

.size paydirt_exit_service, .-paydirt_exit_service

.section .rodata,"a",@progbits
.p2align 2
.Ldistance: .float 1.15
.Lquarter_turn: .float 1.5707963267948966
.Lnegative_quarter_turn: .float -1.5707963267948966
.section .note.GNU-stack,"",@progbits

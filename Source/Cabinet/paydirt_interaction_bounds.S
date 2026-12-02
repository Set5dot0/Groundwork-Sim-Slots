.intel_syntax noprefix
.section .train_code,"ax",@progbits
.global paydirt_interaction_bounds
.hidden paydirt_identity_matches

# The on-foot candidate uses a planar oriented rectangle for both HUD displays.
# RDI holds the machine, EAX is its kind times four. The native code has
# already transformed the player displacement into machine-local X and Z.
paydirt_interaction_bounds:
    pushfq
    cmp eax, 11*4
    jne .Lnative
    push rax
    push rcx
    mov rcx, rdi
    call paydirt_identity_matches
    pop rcx
    test eax, eax
    pop rax
    jz .Lnative

    # Match the cabinet shell and handle together, including the mesh's
    # offset from the saved machine origin. The native nearest-edge and
    # center-aim paths consume different forms of the same displacement.
    subss xmm9, dword ptr [rip + .Lcenter_cos]
    subss xmm1, dword ptr [rip + .Lcenter_cos + 4]
    subps xmm11, xmmword ptr [rip + .Lcenter_z]
    movaps xmm2, xmm12
    mulps xmm2, xmmword ptr [rip + .Lcenter_sin]
    movaps xmm3, xmm13
    mulps xmm3, xmmword ptr [rip + .Lcenter_cos]
    addps xmm2, xmm3
    subps xmm7, xmm2
    movss xmm10, dword ptr [rip + .Lhalf_length]
    movss xmm15, dword ptr [rip + .Lhalf_width]
    popfq
    jmp paydirt_interaction_resume

.Lnative:
    movss xmm15, dword ptr [rax + rcx]
    popfq
    jmp paydirt_interaction_resume

.section .rodata,"a",@progbits
.p2align 4
.Lcenter_cos: .float 0.048, 0.059, 0, 0
.Lcenter_sin: .float 0.059, -0.048, 0, 0
.Lcenter_z:   .float 0, 0.059, 0, 0
.Lhalf_width: .float 0.430
.Lhalf_length: .float 0.322
.section .note.GNU-stack,"",@progbits

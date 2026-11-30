.intel_syntax noprefix
.section .train_code,"ax",@progbits
.global paydirt_static_chassis
.hidden paydirt_identity_matches

# All three PU-44 chassis update calls supply RCX = MachineState+0x44c.
# For a cabinet, let the native wrapper initialize and publish its pose
# with a zero time step. This retains the supplied terrain height and heading.
paydirt_static_chassis:
    cmp byte ptr [rcx + 0x1ca], 11
    jne .Lnative

    push rcx
    sub rsp, 0x20
    lea rcx, [rcx - 0x44c]
    call paydirt_identity_matches
    add rsp, 0x20
    pop rcx
    test eax, eax
    je .Lnative

    # Discard any residual linear/angular rates and accumulated substep time.
    mov dword ptr [rcx + 0x14], 0
    mov dword ptr [rcx + 0x28], 0
    mov qword ptr [rcx + 0x34], 0
    mov qword ptr [rcx + 0x3c], 0
    mov qword ptr [rcx + 0x44], 0
    mov dword ptr [rcx + 0x4c], 0
    mov dword ptr [rsp + 0x40], 0

.Lnative:
    jmp paydirt_native_chassis

.section .note.GNU-stack,"",@progbits

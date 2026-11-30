.intel_syntax noprefix
.section .train_code,"ax",@progbits
.global paydirt_identity_matches
.hidden paydirt_identity_matches
.type paydirt_identity_matches, @function

# Native owned String in RCX. Verify the entire id of a purchased cabinet.
# EAX returns a boolean. All other general and SIMD registers are preserved.
paydirt_identity_matches:
    push rdx
    push r10
    push r11
    test rcx, rcx
    je .Lno
    mov r11, qword ptr [rcx]
    test r11, r11
    jle .Lno
    mov rdx, qword ptr [rcx + 16]
    cmp rdx, r11
    ja .Lno
    cmp rdx, 31
    jb .Lno
    cmp rdx, 50
    ja .Lno
    mov r10, qword ptr [rcx + 8]
    test r10, r10
    je .Lno

    mov rax, qword ptr [r10]
    cmp rax, qword ptr [rip + .Lprefix]
    jne .Lno
    mov eax, dword ptr [r10 + 8]
    cmp eax, dword ptr [rip + .Lprefix + 8]
    jne .Lno
    mov ax, word ptr [r10 + 12]
    cmp ax, word ptr [rip + .Lprefix + 12]
    jne .Lno

    lea r11, [r10 + rdx - 16]
    mov rax, qword ptr [r11]
    cmp rax, qword ptr [rip + .Lsuffix]
    jne .Lno
    mov rax, qword ptr [r11 + 8]
    cmp rax, qword ptr [rip + .Lsuffix + 8]
    jne .Lno

    sub rdx, 30
    add r10, 14
    cmp byte ptr [r10], '0'
    jne .Lcheck_length
    cmp rdx, 1
    jne .Lno
.Lcheck_length:
    cmp rdx, 20
    jne .Ldigits

    # Reject uint64 overflow before accepting a twenty-digit ordinal.
    lea r11, [rip + .Luint64_max]
.Lmaximum:
    movzx eax, byte ptr [r10]
    sub eax, '0'
    cmp eax, 9
    ja .Lno
    add al, '0'
    cmp al, byte ptr [r11]
    ja .Lno
    jb .Ldigits
    inc r10
    inc r11
    dec rdx
    jne .Lmaximum
    jmp .Lyes
.Ldigits:
    movzx eax, byte ptr [r10]
    sub eax, '0'
    cmp eax, 9
    ja .Lno
    inc r10
    dec rdx
    jne .Ldigits
.Lyes:
    mov eax, 1
    jmp .Ldone
.Lno:
    xor eax, eax
.Ldone:
    pop r11
    pop r10
    pop rdx
    ret
.size paydirt_identity_matches, . - paydirt_identity_matches

.section .rodata,"a",@progbits
.Lprefix: .ascii "runtime-spawn-"
.Lsuffix: .ascii "-paydirt-cabinet"
.Luint64_max: .ascii "18446744073709551615"
.section .note.GNU-stack,"",@progbits

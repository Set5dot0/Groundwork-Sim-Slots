.intel_syntax noprefix
.text
.global test_context_entry_prompt, test_overlay_entry_prompt
.global paydirt_context_entry_resume, paydirt_overlay_entry_resume

.macro set_live_registers
    mov eax, 0x1234
    mov ecx, 0x5678
    mov r8d, 0x90ab
    stc
.endm

.macro check_live_registers failure
    jnc \failure
    cmp eax, 0x1234
    jne \failure
    cmp ecx, 0x5678
    jne \failure
    cmp r8d, 0x90ab
    jne \failure
.endm

test_context_entry_prompt:
    set_live_registers
    jmp paydirt_context_entry_prompt
paydirt_context_entry_resume:
    check_live_registers .Lcontext_failed
    mov rax, rdx
    ret
.Lcontext_failed:
    xor eax, eax
    ret

test_overlay_entry_prompt:
    push rbp
    sub rsp, 0x1ec0
    mov rbp, rsp
    mov qword ptr [rbp + 0x1ea0], rdi
    mov qword ptr [rbp + 0x1eb8], rsi
    set_live_registers
    jmp paydirt_overlay_entry_prompt
paydirt_overlay_entry_resume:
    check_live_registers .Loverlay_failed
    mov rax, rdx
    jmp .Loverlay_return
.Loverlay_failed:
    xor eax, eax
.Loverlay_return:
    add rsp, 0x1ec0
    pop rbp
    ret

.section .rodata,"a",@progbits
.global paydirt_stock_entry_format
paydirt_stock_entry_format:
    .byte 10
    .ascii "Enter the "
    .byte 0xc0, 0

.section .note.GNU-stack,"",@progbits

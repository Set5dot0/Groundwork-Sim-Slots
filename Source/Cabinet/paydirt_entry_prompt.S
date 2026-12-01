.intel_syntax noprefix
.section .train_code,"ax",@progbits
.global paydirt_context_entry_prompt, paydirt_overlay_entry_prompt
.hidden paydirt_identity_matches

# The contextual HUD already has the checked machine record in RDI.
paydirt_context_entry_prompt:
    pushfq
    push rax
    push rcx
    mov rcx, rdi
    call .Lselect_format
    pop rcx
    pop rax
    popfq
    jmp paydirt_context_entry_resume

# The other HUD path has the simulation and the checked hover index in its
# current frame. Its native name lookup leaves both entries intact.
paydirt_overlay_entry_prompt:
    pushfq
    push rax
    push rcx
    mov rax, qword ptr [rbp + 0x1eb8]
    imul rax, rax, 0x620
    mov rcx, qword ptr [rbp + 0x1ea0]
    add rax, qword ptr [rcx + 0x2e48]
    mov rcx, rax
    call .Lselect_format
    pop rcx
    pop rax
    popfq
    jmp paydirt_overlay_entry_resume

# Both sites are replacing a LEA into RDX, the Rust format template. The
# native formatter keeps ownership of the resulting string in either case.
.Lselect_format:
    cmp byte ptr [rcx + 0x616], 0x0b
    jne .Lstock
    call paydirt_identity_matches
    test eax, eax
    jz .Lstock
    lea rdx, [rip + .Lplay_slots_format]
    ret
.Lstock:
    lea rdx, [rip + paydirt_stock_entry_format]
    ret

.section .rodata,"a",@progbits
.Lplay_slots_format:
    .byte .Lplay_slots_end - .Lplay_slots
.Lplay_slots:
    .ascii "Play Slots"
.Lplay_slots_end:
    .byte 0

.section .note.GNU-stack,"",@progbits

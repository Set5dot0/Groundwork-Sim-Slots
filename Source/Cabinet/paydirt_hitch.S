.intel_syntax noprefix
.section .train_code,"ax",@progbits

.global paydirt_hitch_visual
.global paydirt_hitch_action
.global paydirt_hitch_hint
.global paydirt_hitch_hud
.global paydirt_hitch_restore
.hidden paydirt_hitch_model_marker

# The pickup assembly system has the loaded model's named nodes and the
# B-tree depth on its stack. Wheel and steering setup still follow the
# pickup route. Skip the four native hitch meshes for the cabinet model.
.type paydirt_hitch_visual, @function
paydirt_hitch_visual:
    pushfq
    push rax
    push rcx
    push rdx
    push r8
    push r9
    push r10
    push r11
    sub rsp, 0x80
    movdqu [rsp + 0x20], xmm0
    movdqu [rsp + 0x30], xmm1
    movdqu [rsp + 0x40], xmm2
    movdqu [rsp + 0x50], xmm3
    movdqu [rsp + 0x60], xmm4
    movdqu [rsp + 0x70], xmm5
    mov rcx, [rbp + 0x990]
    mov rdx, [rbp + 0x970]
    call paydirt_hitch_model_marker
    test eax, eax
    movdqu xmm0, [rsp + 0x20]
    movdqu xmm1, [rsp + 0x30]
    movdqu xmm2, [rsp + 0x40]
    movdqu xmm3, [rsp + 0x50]
    movdqu xmm4, [rsp + 0x60]
    movdqu xmm5, [rsp + 0x70]
    lea rsp, [rsp + 0x80]
    pop r11
    pop r10
    pop r9
    pop r8
    pop rdx
    pop rcx
    pop rax
    jne .Lvisual_skip
    popfq
    mov r15, [rbp + 0x948]
    jmp paydirt_hitch_visual_continue
.Lvisual_skip:
    popfq
    lea r15, [rbp + 0x380]
    jmp paydirt_hitch_visual_wheels
.size paydirt_hitch_visual, . - paydirt_hitch_visual

# The selected record is already bounds-checked and its kind accepted.
# Cancel as in the stock ineligible-machine path, before changing trailers.
.type paydirt_hitch_action, @function
paydirt_hitch_action:
    add rbx, r8
    cmp byte ptr [rbx + 0x616], 11
    jne .Laction_stock
    push rax
    push rcx
    sub rsp, 0x20
    mov rcx, rbx
    call paydirt_identity_matches
    test eax, eax
    lea rsp, [rsp + 0x20]
    pop rcx
    pop rax
    jne paydirt_hitch_action_ineligible
.Laction_stock:
    mov rdi, [rcx + 8]
    jmp paydirt_hitch_action_continue
.size paydirt_hitch_action, . - paydirt_hitch_action

# The common hitchable lookup supplies the pickup trailer prompts.
.type paydirt_hitch_hint, @function
paydirt_hitch_hint:
    cmp byte ptr [rdx + 0x616], 11
    jne .Lhint_stock
    push rax
    push rcx
    sub rsp, 0x20
    mov rcx, rdx
    call paydirt_identity_matches
    test eax, eax
    lea rsp, [rsp + 0x20]
    pop rcx
    pop rax
    jne paydirt_hitch_hint_ineligible
.Lhint_stock:
    movzx eax, byte ptr [rdx + 0x616]
    jmp paydirt_hitch_hint_continue
.size paydirt_hitch_hint, . - paydirt_hitch_hint

# Native HUD also scans the generic trailer list directly.
.type paydirt_hitch_hud, @function
paydirt_hitch_hud:
    cmp byte ptr [rax + 0x616], 11
    jne .Lhud_stock
    push rax
    push rcx
    sub rsp, 0x20
    mov rcx, rax
    call paydirt_identity_matches
    test eax, eax
    lea rsp, [rsp + 0x20]
    pop rcx
    pop rax
    jne paydirt_hitch_hud_next
.Lhud_stock:
    movzx eax, byte ptr [rax + 0x616]
    jmp paydirt_hitch_hud_continue
.size paydirt_hitch_hud, . - paydirt_hitch_hud

# Older saves may already attach a trailer to a purchased cabinet. The
# native invalid-owner branch clears the owner, coupling, and brake state.
.type paydirt_hitch_restore, @function
paydirt_hitch_restore:
    cmp byte ptr [rdi + rax + 0x616], 11
    jne .Lrestore_stock
    push rax
    push rcx
    sub rsp, 0x20
    lea rcx, [rdi + rax]
    call paydirt_identity_matches
    test eax, eax
    lea rsp, [rsp + 0x20]
    pop rcx
    pop rax
    jne paydirt_hitch_restore_detach
.Lrestore_stock:
    cmp byte ptr [rdi + rax + 0x604], 0
    jmp paydirt_hitch_restore_continue
.size paydirt_hitch_restore, . - paydirt_hitch_restore

.section .note.GNU-stack,"",@progbits

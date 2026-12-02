.intel_syntax noprefix
.text
.global probe_moving, probe_attachment, probe_wheels
.global paydirt_moving_shapes_stock, paydirt_moving_shapes_empty
.global paydirt_attachment_shapes_stock, paydirt_attachment_shapes_empty
.global paydirt_pickup_wheels_stock, paydirt_pickup_wheels_empty
.global paydirt_precise_body_resume, probe_precise
probe_precise:
    push rbp
    sub rsp, 0x260
    mov qword ptr [rsp + 0x240], 792
    mov rbp, rsi
    jmp paydirt_precise_body
paydirt_precise_body_resume:
    mov rax, [rsp + 0x240]
    mov [rdx], rbp
    add rsp, 0x260
    pop rbp
    ret

.global probe_rock_specs, paydirt_native_rock_collision
probe_moving:
    push rbx
    mov rdx,rdi
    jmp paydirt_moving_shapes
probe_attachment:
    push rbx
    mov rbx,rdi
    jmp paydirt_attachment_shapes
probe_wheels:
    push rbx
    mov rdx,rdi
    movzx eax,byte ptr [rdx + 0x616]
    jmp paydirt_pickup_wheels

paydirt_moving_shapes_stock:
paydirt_attachment_shapes_stock:
    mov eax,0
    setne al
    jmp .Ldone
paydirt_pickup_wheels_stock:
    mov eax,0
    jmp .Ldone
paydirt_moving_shapes_empty:
paydirt_attachment_shapes_empty:
paydirt_pickup_wheels_empty:
    mov eax,2
.Ldone:
    pop rbx
    ret

probe_rock_specs:
    mov rcx,rdi
    lea rdx,[rip+paydirt_stock_rock_specs]
    mov r8d,5
    mov r9,rsi
    jmp paydirt_rock_collision
paydirt_native_rock_collision:
    mov [r9],rdx
    mov eax,r8d
    ret

.section .rodata
.global paydirt_stock_rock_specs
paydirt_stock_rock_specs:
    .zero 140

.section .note.GNU-stack,"",@progbits

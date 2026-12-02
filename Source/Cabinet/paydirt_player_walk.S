.intel_syntax noprefix
.section .train_code,"ax",@progbits
.hidden paydirt_identity_matches

# All three sites sit inside native functions with an aligned stack and a
# live MachineState. The matcher preserves RDX and SIMD registers. Verify
# identity before suppressing any stock pickup geometry.
.macro cabinet_only machine, empty
    cmp byte ptr [\machine + 0x616], 11
    jne 1f
    push rax
    push rcx
    sub rsp, 0x20
    mov rcx, \machine
    call paydirt_identity_matches
    test eax, eax
    lea rsp, [rsp + 0x20]
    pop rcx
    pop rax
    jne \empty
1:
.endm

.global paydirt_moving_shapes
paydirt_moving_shapes:
    # Native extra-part builder has already initialized an empty Vec.
    cabinet_only rdx, paydirt_moving_shapes_empty
    cmp byte ptr [rdx + 0x604], 0
    jmp paydirt_moving_shapes_stock

.global paydirt_attachment_shapes
paydirt_attachment_shapes:
    # The body Vec is ready. A permanent cabinet has no attached equipment.
    cabinet_only rbx, paydirt_attachment_shapes_empty
    cmp byte ptr [rbx + 0x604], 0
    jmp paydirt_attachment_shapes_stock

.global paydirt_pickup_wheels
paydirt_pickup_wheels:
    # This separate native pass emits four oriented PU-44 wheel colliders.
    # Reuse its own empty Vec and normal epilogue for the cabinet.
    cmp eax, 11
    jne paydirt_pickup_wheels_empty
    cabinet_only rdx, paydirt_pickup_wheels_empty
    jmp paydirt_pickup_wheels_stock

# PU-44 uses its accurate 44-byte shape table regardless of the legacy
# six-float collision specs. RBP points to stock shapes; the byte count
# at [rsp+0x240] terminates the game's native transform-and-append loop.
.global paydirt_precise_body
paydirt_precise_body:
    cabinet_only rdi, .Lfitted
.Lresume:
    lea rcx, [rsp + 0x250]
    jmp paydirt_precise_body_resume
.Lfitted:
    lea rbp, [rip + .Lboxes]
    mov qword ptr [rsp + 0x240], .Lend - .Lboxes
    jmp .Lresume

.section .rodata,"a",@progbits
.p2align 2
.Lboxes:
    .set paydirt_precise_geometry, 1
    .include "paydirt_rock_boxes.inc"
.Lend:

.section .note.GNU-stack,"",@progbits

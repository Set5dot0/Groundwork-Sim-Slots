.intel_syntax noprefix
.section .train_code,"ax",@progbits
.global paydirt_delivery_dispatch
.global paydirt_delivery_format_gate

.equ paydirt_delivery_command_marker, 0xc7
.equ paydirt_delivery_frame_cookie, 0x7b512781d234b000

# Native x64 dispatcher CALL at 0x14750270c. Argument 6 is a byte (ordinary
# placed flag) in an 8-byte Windows ABI slot. Set a private high-word cookie
# only on the dedicated command marker and pass the ordinary flag zero.
paydirt_delivery_dispatch:
    movzx r10d, byte ptr [rsp + 0x30]
    cmp dl, 11
    jne .Ldispatch_native
    cmp r10b, paydirt_delivery_command_marker
    jne .Ldispatch_native
    movabs r10, paydirt_delivery_frame_cookie
.Ldispatch_native:
    mov qword ptr [rsp + 0x30], r10
    jmp paydirt_native_deliver_vehicle

# First identity formatter CALL at 0x14732ce4c. Both the verified caller PC
# and exact cookie must match. Untagged direct callers retain stock formatting.
paydirt_delivery_format_gate:
    lea r10, [rip + paydirt_delivery_dispatch_resume]
    cmp qword ptr [rbp + 0x8c8], r10
    jne .Lformat_native
    movabs r10, paydirt_delivery_frame_cookie
    cmp qword ptr [rbp + 0x8f8], r10
    jne .Lformat_native
    cmp dil, 11
    jne .Lformat_native
    mov r9, r13
    jmp paydirt_delivery_format
.Lformat_native:
    jmp paydirt_native_runtime_formatter

.section .note.GNU-stack,"",@progbits

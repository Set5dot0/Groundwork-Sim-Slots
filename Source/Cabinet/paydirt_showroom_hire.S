.intel_syntax noprefix
.text

.globl paydirt_showroom_hire_eligibility
.type paydirt_showroom_hire_eligibility,@function
paydirt_showroom_hire_eligibility:
    /* This store feeds the native Hire label, appearance and action. RAX
       is overwritten before the continuation uses it again. */
    mov byte ptr [rbp+0x7b8], al
    lea rax, [rip+paydirt_showroom_row]
    cmp qword ptr [rbp+0x7a8], rax
    jne .Lcontinue
    mov byte ptr [rbp+0x7b8], 0
.Lcontinue:
    jmp paydirt_showroom_hire_continue
.size paydirt_showroom_hire_eligibility, .-paydirt_showroom_hire_eligibility

.section .note.GNU-stack,"",@progbits

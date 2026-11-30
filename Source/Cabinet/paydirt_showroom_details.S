.intel_syntax noprefix
.section .train_code,"ax",@progbits
.global paydirt_detail_header, paydirt_detail_label
.hidden paydirt_showroom_row

.macro DEALER_LABEL name, stock_continuation, custom_continuation
\name:
    pushfq
    lea rcx, [rip + paydirt_showroom_row]
    cmp qword ptr [rbp + 0x7a8], rcx
    jne .Lstock_\@
    popfq
    lea r8, [rip + .Lname]
    mov r9d, .Lname_end - .Lname
    lea rcx, [rbp + 0x340]
    jmp \custom_continuation
.Lstock_\@:
    popfq
    lea rcx, [rip + paydirt_stock_dealer_names]
    jmp \stock_continuation
.endm

DEALER_LABEL paydirt_detail_header, paydirt_detail_header_stock, paydirt_detail_header_custom
DEALER_LABEL paydirt_detail_label, paydirt_detail_label_stock, paydirt_detail_label_custom

.Lname:
    .ascii "Paydirt Slot Machine"
.Lname_end:
.section .note.GNU-stack,"",@progbits

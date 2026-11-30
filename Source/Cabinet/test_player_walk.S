.intel_syntax noprefix
.text
.global probe_walk
.global paydirt_player_walk_stock, paydirt_player_walk_rectangular

# Recreate the relevant register and stack state of the 0.1.4.8 callsite.
probe_walk:
    push r15
    mov r15, rdi
    mov eax, esi
    jmp paydirt_player_walk

paydirt_player_walk_stock:
    mov eax, 0
    setne al
    pop r15
    ret

paydirt_player_walk_rectangular:
    movss dword ptr [rdx], xmm6
    movss dword ptr [rdx + 4], xmm7
    mov eax, 2
    pop r15
    ret

.section .note.GNU-stack,"",@progbits

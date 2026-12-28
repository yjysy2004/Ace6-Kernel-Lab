// Static arm64 reader: openat, read, write, exit. No input or dynamic loader.
.section .rodata
path: .asciz "/proc/ace6_health"
.text
.global _start
_start:
    mov x0, #-100
    adr x1, path
    mov x2, #0
    mov x3, #0
    mov x8, #56
    svc #0
    tbnz x0, #63, fail
    sub sp, sp, #4096
    mov x1, sp
    mov x2, #4096
    mov x8, #63
    svc #0
    cmp x0, #0
    ble fail
    mov x2, x0
    mov x0, #1
    mov x1, sp
    mov x8, #64
    svc #0
    cmp x0, x2
    bne fail
    mov x0, #0
    b done
fail:
    mov x0, #1
done:
    mov x8, #93
    svc #0

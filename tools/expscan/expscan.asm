CPU 8086
; EXPSCAN - HeadStart Explorer hardware scan (8086, DOS 3.0+). Writes a text report to
; standard output:  EXPSCAN [/R] [/N] [/W]  > A:\SCAN.TXT
;
;   /R  also read the ROMDOS ROM banks through port 298h (briefly hides the top 32K of the
;       BIOS while a bank other than 0 is selected; interrupts are off meanwhile)
;   /N  skip the port 208h / DC000 window test
;   /W  write-test upper-memory blocks to find RAM (default: read-only classification)
;
; I/O ports used: 208h (window test, unless /N) and 298h (only with /R). No other port is
; read or written. Everything written to memory is restored, with interrupts disabled.
; Techniques follow InfoPlus 1.58 (public domain) where it covers the same ground.
; Assemble: nasm -f bin -o EXPSCAN.COM expscan.asm
; (c) 2026 the headstart-explorer-ram-upgrade project contributors; see LICENSE notes in README.

        org     100h

start:
        cld
        ; ---- command line
        mov     si, 81h
.parse: lodsb
        cmp     al, 13
        je      .pdone
        cmp     al, '/'
        jne     .parse
        lodsb
        and     al, 0DFh
        cmp     al, 'R'
        jne     .p1
        mov     byte [opt_rom], 1
        jmp     .parse
.p1:    cmp     al, 'N'
        jne     .p2
        mov     byte [opt_nowin], 1
        jmp     .parse
.p2:    cmp     al, 'W'
        jne     .parse
        mov     byte [opt_write], 1
        jmp     .parse
.pdone:
        mov     si, s_title
        call    puts

        ; ---- DOS and BIOS basics
        mov     si, s_dos
        call    puts
        mov     ah, 30h
        int     21h
        push    ax
        xor     ah, ah
        call    putdec
        mov     dl, '.'
        call    putc
        pop     ax
        mov     al, ah
        xor     ah, ah
        cmp     al, 10
        jae     .dv
        push    ax
        mov     dl, '0'
        call    putc
        pop     ax
.dv:    call    putdec
        call    crlf

        mov     si, s_bdate                 ; BIOS date at F000:FFF5
        call    puts
        push    ds
        mov     ax, 0F000h
        mov     ds, ax
        mov     si, 0FFF5h
        mov     cx, 8
        call    putn_far
        pop     ds
        call    crlf

        mov     si, s_mem
        call    puts
        int     12h
        call    putdec
        mov     si, s_kb
        call    puts
        mov     si, s_equip
        call    puts
        int     11h
        call    puthex4
        call    crlf

        call    vt_report
        call    uma_scan
        cmp     byte [opt_nowin], 0
        jne     .nowin
        call    window_test
.nowin: call    ems_report
        cmp     byte [opt_rom], 0
        je      .norom
        call    rom_banks
.norom:
        mov     si, s_end
        call    puts
        mov     ax, 4C00h
        int     21h

; ======================================================================= HeadStart "VT"
vt_report:
        mov     si, s_vt
        call    puts
        push    es
        mov     di, 5654h                   ; 'VT'
        mov     ah, 0C0h
        int     15h
        jc      .none
        cmp     di, 5654h
        je      .none
        mov     [vt_seg], es
        mov     bx, [es:di-3]
        mov     [vt_tab], bx
        ; banner (up to 66 printable chars at ES:DI)
        mov     si, s_banner
        call    puts
        push    ds
        push    es
        pop     ds
        mov     si, di
        mov     cx, 66
        call    putn_far
        pop     ds
        call    crlf
        mov     si, s_vttab
        call    puts
        mov     ax, [vt_seg]
        call    puthex4
        mov     dl, ':'
        call    putc
        mov     ax, [vt_tab]
        call    puthex4
        call    crlf
        ; settings 0..15
        mov     si, s_settings
        call    puts
        xor     cx, cx
.set:   mov     al, cl
        call    read_setting
        jc      .sfail
        call    puthex4
        jmp     .snext
.sfail: mov     si, s_dash4
        call    puts
.snext: mov     dl, ' '
        call    putc
        inc     cx
        cmp     cx, 8
        jne     .s8
        call    crlf
        mov     si, s_indent
        call    puts
.s8:    cmp     cx, 16
        jb      .set
        call    crlf
        pop     es
        ret
.none:  mov     si, s_novt
        call    puts
        mov     word [vt_seg], 0
        pop     es
        ret

; AL = setting index -> AX = value, CF = 1 if the BIOS refused (ZF clear)
read_setting:
        push    bx
        push    cx
        push    dx
        push    si
        push    di
        push    bp
        push    es
        mov     ah, al
        mov     es, [vt_seg]
        mov     di, [vt_tab]
        add     di, 8
        call    far [es:di]
        mov     ax, bp
        pop     es
        pop     bp
        pop     di
        pop     si
        pop     dx
        pop     cx
        pop     bx
        jnz     .bad
        clc
        ret
.bad:   stc
        ret

; ======================================================================= upper memory
; 128 blocks of 2K from C000h. Codes: R = option ROM start, r = rest of a ROM,
; M = RAM (only with /W), - = empty (reads FFh), D = data without a ROM header,
; W = the RAM Pac window DC000-DFFFF (tested separately; never counted as free).
uma_scan:
        mov     si, s_uma
        call    puts
        push    es
        mov     di, blk
        mov     bx, 0C000h                  ; segment
        xor     bp, bp                      ; block index
.blk:   cmp     bp, 128
        jae     .done
        mov     es, bx
        cmp     word [es:0], 0AA55h
        jne     .noroM
        mov     al, [es:2]
        or      al, al
        jz      .noroM
        ; ROM: size = AL*512 bytes; blocks = (AL+3)/4
        call    rom_list
        xor     ah, ah
        add     ax, 3
        shr     ax, 1
        shr     ax, 1
        mov     cx, ax
        mov     byte [di], 'R'
        inc     di
        inc     bp
        add     bx, 80h
        dec     cx
        jz      .blk
.rr:    cmp     bp, 128
        jae     .done
        mov     byte [di], 'r'
        inc     di
        inc     bp
        add     bx, 80h
        loop    .rr
        jmp     .blk
.noroM: cmp     bx, 0DC00h                  ; DC000-DFFFF is the RAM Pac window:
        jb      .cls                        ; never offered as free space
        cmp     bx, 0E000h
        jae     .cls
        mov     al, 'W'
        jmp     .st
.cls:   call    classify                    ; AL = code
.st:    mov     [di], al
        inc     di
        inc     bp
        add     bx, 80h
        jmp     .blk
.done:  pop     es
        ; map, 8 blocks (16K) per line
        mov     si, s_map
        call    puts
        mov     si, blk
        mov     bx, 0C000h
        mov     cx, 16
.line:  push    cx
        mov     ax, bx
        call    puthex4
        mov     dl, ' '
        call    putc
        mov     cx, 8
.ch:    lodsb
        mov     dl, al
        call    putc
        loop    .ch
        call    crlf
        add     bx, 400h
        pop     cx
        loop    .line
        ; free 64K frames (16K aligned) and free 16K areas
        mov     si, s_frames
        call    puts
        xor     bx, bx                      ; first block of candidate
        xor     dx, dx                      ; found flag
.fr:    cmp     bx, 128-32+1
        jae     .frdone
        mov     cx, 32
        mov     si, blk
        add     si, bx
.fc:    lodsb
        cmp     al, '-'
        jne     .fno
        loop    .fc
        mov     ax, bx                      ; segment = C000h + bx*80h
        mov     cl, 7
        shl     ax, cl
        add     ax, 0C000h
        call    puthex4
        mov     dl, ' '
        call    putc
        inc     dx
.fno:   add     bx, 8
        jmp     .fr
.frdone:
        or      dx, dx
        jnz     .fr1
        mov     si, s_none
        call    puts
.fr1:   call    crlf
        mov     si, s_free16
        call    puts
        xor     bx, bx
        xor     dx, dx
.f16:   cmp     bx, 128-8+1
        jae     .f16d
        mov     cx, 8
        mov     si, blk
        add     si, bx
.f16c:  lodsb
        cmp     al, '-'
        jne     .f16n
        loop    .f16c
        mov     ax, bx
        mov     cl, 7
        shl     ax, cl
        add     ax, 0C000h
        call    puthex4
        mov     dl, ' '
        call    putc
        inc     dx
.f16n:  add     bx, 8
        jmp     .f16
.f16d:  or      dx, dx
        jnz     .f16e
        mov     si, s_none
        call    puts
.f16e:  call    crlf
        ret

; ES = block segment -> AL = code ('-', 'D' or 'M')
classify:
        push    cx
        push    si
        ; all-FF test at 16 spread offsets
        xor     si, si
        mov     cx, 16
.ff:    cmp     byte [es:si], 0FFh
        jne     .notff
        add     si, 128
        loop    .ff
        mov     al, '-'
        jmp     .w
.notff: mov     al, 'D'
.w:     cmp     byte [opt_write], 0
        je      .out
        ; write test at offset 0 (interrupts off, value restored)
        push    ax
        cli
        mov     ah, [es:0]
        mov     al, ah
        not     al
        mov     [es:0], al
        jmp     short $+2
        mov     cl, [es:0]
        mov     [es:0], ah
        sti
        cmp     cl, al
        pop     ax
        jne     .out
        mov     al, 'M'
.out:   pop     si
        pop     cx
        ret

; ES:0 = option ROM, AL = size in 512-byte units. Prints one line.
rom_list:
        push    ax
        push    bx
        push    cx
        push    dx
        push    si
        mov     si, s_rom
        call    puts
        mov     ax, es
        call    puthex4
        mov     si, s_size
        call    puts
        pop     si
        pop     dx
        pop     cx
        pop     bx
        pop     ax
        push    ax
        push    bx
        push    cx
        push    dx
        push    si
        xor     ah, ah
        shr     ax, 1                       ; KB = units / 2
        call    putdec
        mov     si, s_kb_sum
        call    puts
        ; checksum over AL*512 bytes
        pop     si
        pop     dx
        pop     cx
        pop     bx
        pop     ax
        push    ax
        push    bx
        push    cx
        push    dx
        push    si
        mov     cl, 9
        xor     ah, ah
        shl     ax, cl                      ; bytes (wraps to 0 for 128 units = 64K)
        mov     cx, ax
        xor     si, si
        xor     dl, dl
.cs:    add     dl, [es:si]
        inc     si
        loop    .cs
        mov     al, dl
        call    puthex2
        or      dl, dl
        jnz     .csbad
        mov     si, s_ok
        jmp     .csp
.csbad: mov     si, s_bad
.csp:   call    puts
        ; first printable run of >= 6 chars in the first 256 bytes
        xor     si, si
.find:  cmp     si, 250
        jae     .noname
        xor     cx, cx
.run:   mov     al, [es:si]
        cmp     al, 20h
        jb      .endrun
        cmp     al, 7Eh
        ja      .endrun
        inc     si
        inc     cx
        cmp     cx, 50
        jb      .run
.endrun:
        cmp     cx, 6
        jae     .name
        inc     si
        jmp     .find
.name:  sub     si, cx
        mov     dl, '"'
        call    putc
        push    ds
        push    es
        pop     ds
        call    putn_far
        pop     ds
        mov     dl, '"'
        call    putc
.noname:
        call    crlf
        pop     si
        pop     dx
        pop     cx
        pop     bx
        pop     ax
        ret

; ======================================================================= port 208h window
window_test:
        mov     si, s_win
        call    puts
        push    es
        mov     ax, 0DC00h
        mov     es, ax
        mov     dx, 208h
        cli
        ; window disabled: what does DC00:0 read?
        mov     al, 00h
        out     dx, al
        mov     ax, [es:0]
        mov     [w_off], ax
        ; bank 0, write test (as the Explorer GUI does)
        mov     al, 80h
        out     dx, al
        mov     bx, [es:0]
        mov     word [es:0], 0A55Ah
        mov     cx, [es:0]
        mov     [es:0], bx
        mov     [w_test], cx
        ; bank count: save word 0 of banks 0..127, write markers, read back, restore
        xor     si, si
.sv:    mov     ax, si
        or      al, 80h
        out     dx, al
        mov     ax, [es:0]
        mov     bx, si
        shl     bx, 1
        mov     [wsave+bx], ax
        inc     si
        cmp     si, 128
        jb      .sv
        xor     si, si
.mk:    mov     ax, si
        or      al, 80h
        out     dx, al
        mov     ax, si
        or      ax, 0C300h
        mov     [es:0], ax
        inc     si
        cmp     si, 128
        jb      .mk
        xor     si, si
        xor     di, di                      ; banks that kept their own marker
.ck:    mov     ax, si
        or      al, 80h
        out     dx, al
        mov     ax, si
        or      ax, 0C300h
        cmp     [es:0], ax
        jne     .ck1
        inc     di
.ck1:   inc     si
        cmp     si, 128
        jb      .ck
        mov     si, 127
.rs:    mov     ax, si
        or      al, 80h
        out     dx, al
        mov     bx, si
        shl     bx, 1
        mov     ax, [wsave+bx]
        mov     [es:0], ax
        dec     si
        jns     .rs
        mov     al, 80h                     ; leave bank 0 selected, window on
        out     dx, al
        sti
        pop     es
        ; report
        mov     si, s_woff
        call    puts
        mov     ax, [w_off]
        call    puthex4
        call    crlf
        mov     si, s_wtest
        call    puts
        mov     ax, [w_test]
        call    puthex4
        cmp     ax, 0A55Ah
        jne     .wno
        mov     si, s_wyes
        jmp     .wp
.wno:   mov     si, s_wnot
.wp:    call    puts
        mov     si, s_wbanks
        call    puts
        mov     ax, di
        call    putdec
        mov     si, s_wbanks2
        call    puts
        ret

; ======================================================================= EMS
ems_report:
        mov     si, s_ems
        call    puts
        push    es
        mov     ax, 3567h
        int     21h
        mov     di, 0Ah
        mov     si, s_emmname
        mov     cx, 8
        repe    cmpsb
        pop     es
        jne     .none
        mov     ah, 46h
        int     67h
        push    ax
        mov     si, s_emsver
        call    puts
        pop     ax
        mov     dl, al
        mov     cl, 4
        shr     al, cl
        add     al, '0'
        push    dx
        mov     dl, al
        call    putc
        mov     dl, '.'
        call    putc
        pop     dx
        and     dl, 0Fh
        add     dl, '0'
        call    putc
        mov     si, s_emsframe
        call    puts
        mov     ah, 41h
        int     67h
        mov     ax, bx
        call    puthex4
        mov     si, s_emspages
        call    puts
        mov     ah, 42h
        int     67h
        push    bx
        mov     ax, dx
        call    putdec
        mov     si, s_emsfree
        call    puts
        pop     ax
        call    putdec
        call    crlf
        ret
.none:  mov     si, s_noems
        call    puts
        ret

; ======================================================================= ROM banks (/R)
rom_banks:
        mov     si, s_rb
        call    puts
        push    es
        mov     ax, 0E000h
        mov     es, ax
        mov     dx, 298h
        xor     bx, bx
.b:     cli
        mov     al, bl
        out     dx, al
        mov     di, [es:0]                  ; header word (55AAh expected)
        mov     si, [es:7]                  ; "RO" of "ROMDOS"
        xor     al, al
        out     dx, al                      ; back to bank 0 at once
        sti
        mov     dl, ' '
        call    putc
        mov     al, bl
        xor     ah, ah
        call    putdec
        mov     dl, ':'
        call    putc
        cmp     di, 0AA55h
        jne     .nob
        cmp     si, 'RO'
        jne     .nob
        mov     dl, 'Y'
        call    putc
        jmp     .bn
.nob:   mov     dl, '-'
        call    putc
.bn:    mov     dx, 298h
        inc     bx
        cmp     bx, 8
        jb      .b
        pop     es
        call    crlf
        mov     si, s_rb2
        call    puts
        ret

; ======================================================================= output helpers
putc:   push    ax                          ; DL = char
        mov     ah, 02h
        int     21h
        pop     ax
        ret
crlf:   push    dx
        mov     dl, 13
        call    putc
        mov     dl, 10
        call    putc
        pop     dx
        ret
puts:   push    ax                          ; DS:SI = zero-terminated string
        push    dx
.l:     lodsb
        or      al, al
        jz      .e
        mov     dl, al
        call    putc
        jmp     .l
.e:     pop     dx
        pop     ax
        ret
putn_far:                                   ; DS:SI, CX chars; non-printables as '.'
        push    ax
        push    dx
        jcxz    .e
.l:     lodsb
        cmp     al, 20h
        jb      .dot
        cmp     al, 7Eh
        jbe     .p
.dot:   mov     al, '.'
.p:     mov     dl, al
        call    putc
        loop    .l
.e:     pop     dx
        pop     ax
        ret
puthex4:
        push    ax
        mov     al, ah
        call    puthex2
        pop     ax
puthex2:
        push    ax
        push    cx
        mov     ah, al
        mov     cl, 4
        shr     al, cl
        call    .nib
        mov     al, ah
        and     al, 0Fh
        call    .nib
        pop     cx
        pop     ax
        ret
.nib:   push    dx
        add     al, '0'
        cmp     al, '9'
        jbe     .n
        add     al, 7
.n:     mov     dl, al
        call    putc
        pop     dx
        ret
putdec: push    ax                          ; AX unsigned
        push    bx
        push    cx
        push    dx
        mov     bx, 10
        xor     cx, cx
.d:     xor     dx, dx
        div     bx
        push    dx
        inc     cx
        or      ax, ax
        jnz     .d
.o:     pop     dx
        add     dl, '0'
        call    putc
        loop    .o
        pop     dx
        pop     cx
        pop     bx
        pop     ax
        ret

; ======================================================================= data
s_title     db 'EXPSCAN 0.1 - HeadStart Explorer hardware scan', 13, 10
            db 'Ports used: 208h (window test), 298h (only with /R). Memory writes are restored.', 13, 10, 13, 10, 0
s_dos       db 'DOS version          : ', 0
s_bdate     db 'BIOS date (F000:FFF5): ', 0
s_mem       db 'Memory (INT 12h)     : ', 0
s_kb        db ' KB', 13, 10, 0
s_equip     db 'Equipment (INT 11h)  : ', 0
s_vt        db 13, 10, '[HeadStart BIOS extensions, INT 15h AH=C0h DI="VT"]', 13, 10, 0
s_novt      db 'not found', 13, 10, 0
s_banner    db 'Banner      : ', 0
s_vttab     db 'Ext. table  : ', 0
s_settings  db 'Settings 0-F: ', 0
s_indent    db '              ', 0
s_dash4     db '----', 0
s_uma       db 13, 10, '[Upper memory C000-FFFF, 2K blocks]', 13, 10, 0
s_rom       db 'ROM at ', 0
s_size      db '  size ', 0
s_kb_sum    db ' KB  checksum ', 0
s_ok        db ' ok  ', 0
s_bad       db ' BAD ', 0
s_map       db 'Map (R=ROM r=ROM cont. M=RAM -=empty D=data W=RAM Pac window, 8 x 2K per line):', 13, 10, 0
s_frames    db 'Free 64K frames (16K aligned): ', 0
s_free16    db 'Free 16K areas               : ', 0
s_none      db 'none', 0
s_win       db 13, 10, '[RAM Pac window: port 208h, DC00:0000]', 13, 10, 0
s_woff      db 'Window off (OUT 208h,00h), DC00:0 reads : ', 0
s_wtest     db 'Bank 0 write 0A55Ah, reads back         : ', 0
s_wyes      db '  -> window present', 13, 10, 0
s_wnot      db '  -> no window (no RAM Pac?)', 13, 10, 0
s_wbanks    db 'Distinct banks decoded (of 128 tried)   : ', 0
s_wbanks2   db 13, 10, 0
s_ems       db 13, 10, '[EMS]', 13, 10, 0
s_noems     db 'no EMS driver', 13, 10, 0
s_emmname   db 'EMMXXXX0'
s_emsver    db 'LIM version ', 0
s_emsframe  db '  frame ', 0
s_emspages  db '  pages total/free ', 0
s_emsfree   db '/', 0
s_rb        db 13, 10, '[ROM banks at E000 via port 298h, Y = ROMDOS header]', 13, 10, 0
s_rb2       db 'Bank 0 re-selected.', 13, 10, 0
s_end       db 13, 10, 'End of report.', 13, 10, 0

opt_rom     db 0
opt_nowin   db 0
opt_write   db 0
vt_seg      dw 0
vt_tab      dw 0
w_off       dw 0
w_test      dw 0
blk         times 128 db 0
wsave       times 128 dw 0

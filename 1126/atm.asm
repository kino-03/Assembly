; ==========================================================
;  ATM Bank Program  (MASM 32-bit + Native Win32 API)
;  Features : balance check / deposit / withdraw / exit
;             optional initial balance via CLI argument
;  Errors   : insufficient balance, invalid amount, invalid menu
; ==========================================================
.386
.model flat, stdcall
option casemap:none

; Windows API Constants
STD_INPUT_HANDLE  EQU -10
STD_OUTPUT_HANDLE EQU -11

; Windows API Prototypes (kernel32.lib)
GetStdHandle    PROTO :DWORD
GetCommandLineA PROTO
WriteFile       PROTO :DWORD, :DWORD, :DWORD, :DWORD, :DWORD
ReadFile        PROTO :DWORD, :DWORD, :DWORD, :DWORD, :DWORD
ExitProcess     PROTO :DWORD

includelib kernel32.lib

.data
balance       DWORD 10000                       ; default initial balance

; Win32 I/O Handles & Buffers
hStdIn        DWORD ?
hStdOut       DWORD ?
bytesWritten  DWORD ?
bytesRead     DWORD ?
crlfBytes     BYTE  13, 10, 0
numBuf        BYTE  16 DUP(0)
inBuf         BYTE  128 DUP(0)

; UI & Status Messages
menuTitle     BYTE  "=========== ATM ===========", 0
menuItem1     BYTE  "  1. Check balance", 0
menuItem2     BYTE  "  2. Deposit", 0
menuItem3     BYTE  "  3. Withdraw", 0
menuItem4     BYTE  "  4. Exit", 0
menuLine      BYTE  "===========================", 0
menuPrompt    BYTE  "Select (1-4): ", 0

msgBalance    BYTE  "Current balance : ", 0
msgDepPrompt  BYTE  "Deposit amount  : ", 0
msgWdPrompt   BYTE  "Withdraw amount : ", 0
msgDepOk      BYTE  "[OK] Deposit complete. Balance : ", 0
msgWdOk       BYTE  "[OK] Withdraw complete. Balance : ", 0
errInsuff     BYTE  "[ERROR] Insufficient balance!", 0
errAmount     BYTE  "[ERROR] Amount must be greater than 0.", 0
errMenu       BYTE  "[ERROR] Invalid menu. Please select 1-4.", 0
msgBye        BYTE  "Thank you. Goodbye!", 0

.code
; ----------------------------------------------------------
;  main : initialize handles, parse CLI balance, run menu loop
; ----------------------------------------------------------
main PROC
    invoke GetStdHandle, STD_OUTPUT_HANDLE
    mov    hStdOut, eax
    invoke GetStdHandle, STD_INPUT_HANDLE
    mov    hStdIn, eax

    call   InitBalanceFromCmdLine

MenuLoop:
    call  ShowMenu
    call  ReadInt32                ; EAX = selected number (OF=1 if invalid)
    jo    BadMenu
    call  PrintCrlf

    cmp   eax, 1
    je    DoBalance
    cmp   eax, 2
    je    DoDeposit
    cmp   eax, 3
    je    DoWithdraw
    cmp   eax, 4
    je    DoExit

BadMenu:
    mov   edx, OFFSET errMenu
    call  PrintString
    call  PrintCrlf
    call  PrintCrlf
    jmp   MenuLoop

DoBalance:
    call  ShowBalance
    jmp   MenuLoop

DoDeposit:
    call  Deposit
    jmp   MenuLoop

DoWithdraw:
    call  Withdraw
    jmp   MenuLoop

DoExit:
    mov   edx, OFFSET msgBye
    call  PrintString
    call  PrintCrlf
    invoke ExitProcess, 0
main ENDP

; ----------------------------------------------------------
;  InitBalanceFromCmdLine : parse optional 1st CLI argument
;                           e.g. atm.exe 50000 -> balance = 50000
;                           keeps default 10000 if omitted/invalid
; ----------------------------------------------------------
InitBalanceFromCmdLine PROC USES eax ecx edx esi
    invoke GetCommandLineA
    mov    esi, eax

SkipProgLead:
    mov    al, [esi]
    cmp    al, ' '
    je     NextProgLead
    cmp    al, 9
    je     NextProgLead
    jmp    SkipProgName
NextProgLead:
    inc    esi
    jmp    SkipProgLead

SkipProgName:
    cmp    BYTE PTR [esi], '"'     ; handle quoted executable path ("C:\...\atm.exe")
    jne    UnquotedProgLoop

QuotedProgLoop:
    inc    esi
    mov    al, [esi]
    test   al, al
    jz     CmdDone
    cmp    al, '"'
    jne    QuotedProgLoop
    inc    esi                     ; consume closing quote
    jmp    SkipArgSpace

UnquotedProgLoop:
    mov    al, [esi]
    test   al, al
    jz     CmdDone
    cmp    al, ' '
    je     SkipArgSpace
    cmp    al, 9
    je     SkipArgSpace
    inc    esi
    jmp    UnquotedProgLoop

SkipArgSpace:
    mov    al, [esi]
    cmp    al, ' '
    je     NextArgSpace
    cmp    al, 9
    je     NextArgSpace
    jmp    CheckArgStart
NextArgSpace:
    inc    esi
    jmp    SkipArgSpace

CheckArgStart:
    mov    al, [esi]
    test   al, al
    jz     CmdDone                 ; no argument provided -> keep default
    cmp    al, '+'
    jne    ParseArgDigits
    inc    esi                     ; allow optional '+'

ParseArgDigits:
    xor    eax, eax                ; parsed balance
    xor    ecx, ecx                ; digit count

ArgDigitLoop:
    movzx  edx, BYTE PTR [esi]
    test   dl, dl
    jz     ArgFinish
    cmp    dl, ' '
    je     ArgFinish
    cmp    dl, 9
    je     ArgFinish
    cmp    dl, 13
    je     ArgFinish
    cmp    dl, 10
    je     ArgFinish

    cmp    dl, '0'
    jb     CmdDone                 ; invalid character -> keep default
    cmp    dl, '9'
    ja     CmdDone

    sub    dl, '0'
    imul   eax, 10
    jo     CmdDone                 ; overflow (> 2,147,483,647) -> keep default
    add    eax, edx
    jo     CmdDone

    inc    ecx
    inc    esi
    jmp    ArgDigitLoop

ArgFinish:
    test   ecx, ecx
    jz     CmdDone                 ; no digits found -> keep default
    mov    balance, eax

CmdDone:
    ret
InitBalanceFromCmdLine ENDP

; ----------------------------------------------------------
;  ShowMenu : print the menu
; ----------------------------------------------------------
ShowMenu PROC USES edx
    mov   edx, OFFSET menuTitle
    call  PrintString
    call  PrintCrlf
    mov   edx, OFFSET menuItem1
    call  PrintString
    call  PrintCrlf
    mov   edx, OFFSET menuItem2
    call  PrintString
    call  PrintCrlf
    mov   edx, OFFSET menuItem3
    call  PrintString
    call  PrintCrlf
    mov   edx, OFFSET menuItem4
    call  PrintString
    call  PrintCrlf
    mov   edx, OFFSET menuLine
    call  PrintString
    call  PrintCrlf
    mov   edx, OFFSET menuPrompt
    call  PrintString
    ret
ShowMenu ENDP

; ----------------------------------------------------------
;  ShowBalance : print current balance
; ----------------------------------------------------------
ShowBalance PROC USES eax edx
    mov   edx, OFFSET msgBalance
    call  PrintString
    mov   eax, balance
    call  PrintUInt
    call  PrintCrlf
    call  PrintCrlf
    ret
ShowBalance ENDP

; ----------------------------------------------------------
;  Deposit : balance = balance + amount  (amount must be > 0)
; ----------------------------------------------------------
Deposit PROC USES eax edx
    mov   edx, OFFSET msgDepPrompt
    call  PrintString
    call  ReadInt32                ; EAX = amount
    jo    DepBad                   ; non-numeric or overflow
    cmp   eax, 0
    jle   DepBad                   ; 0 or negative -> error

    add   balance, eax             ; deposit
    mov   edx, OFFSET msgDepOk
    call  PrintString
    mov   eax, balance
    call  PrintUInt
    call  PrintCrlf
    call  PrintCrlf
    ret

DepBad:
    mov   edx, OFFSET errAmount
    call  PrintString
    call  PrintCrlf
    call  PrintCrlf
    ret
Deposit ENDP

; ----------------------------------------------------------
;  Withdraw : balance = balance - amount
;             error if amount <= 0 or amount > balance
; ----------------------------------------------------------
Withdraw PROC USES eax edx
    mov   edx, OFFSET msgWdPrompt
    call  PrintString
    call  ReadInt32                ; EAX = amount
    jo    WdBadAmount
    cmp   eax, 0
    jle   WdBadAmount              ; 0 or negative -> error

    cmp   eax, balance
    jg    WdInsufficient           ; amount > balance -> error

    sub   balance, eax             ; withdraw
    mov   edx, OFFSET msgWdOk
    call  PrintString
    mov   eax, balance
    call  PrintUInt
    call  PrintCrlf
    call  PrintCrlf
    ret

WdInsufficient:
    mov   edx, OFFSET errInsuff
    call  PrintString
    call  PrintCrlf
    call  PrintCrlf
    ret

WdBadAmount:
    mov   edx, OFFSET errAmount
    call  PrintString
    call  PrintCrlf
    call  PrintCrlf
    ret
Withdraw ENDP

; ==========================================================
;  Win32 Native I/O Helpers (Replaces Irvine32 procedures)
; ==========================================================

; ----------------------------------------------------------
;  PrintString : write null-terminated string at EDX to stdout
; ----------------------------------------------------------
PrintString PROC USES eax ecx edx edi
    mov   edi, edx
    xor   ecx, ecx
LenLoop:
    cmp   BYTE PTR [edi + ecx], 0
    je    LenDone
    inc   ecx
    jmp   LenLoop
LenDone:
    test  ecx, ecx
    jz    PrintDone
    invoke WriteFile, hStdOut, edx, ecx, ADDR bytesWritten, 0
PrintDone:
    ret
PrintString ENDP

; ----------------------------------------------------------
;  PrintCrlf : write CR+LF (\r\n) to stdout
; ----------------------------------------------------------
PrintCrlf PROC USES eax ecx edx
    invoke WriteFile, hStdOut, OFFSET crlfBytes, 2, ADDR bytesWritten, 0
    ret
PrintCrlf ENDP

; ----------------------------------------------------------
;  PrintUInt : print unsigned 32-bit integer in EAX
; ----------------------------------------------------------
PrintUInt PROC USES eax ebx edx edi
    lea   edi, numBuf + 15
    mov   BYTE PTR [edi], 0
    mov   ebx, 10

ConvertLoop:
    xor   edx, edx
    div   ebx                      ; EAX = quotient, EDX = remainder
    add   dl, '0'
    dec   edi
    mov   [edi], dl
    test  eax, eax
    jnz   ConvertLoop

    mov   edx, edi
    call  PrintString
    ret
PrintUInt ENDP

; ----------------------------------------------------------
;  ReadInt32 : read signed 32-bit int from stdin into EAX
;              Sets OF=1 on invalid/empty/overflow input
;              Exits cleanly on EOF (important for web pipes)
; ----------------------------------------------------------
ReadInt32 PROC USES ebx ecx edx esi
    invoke ReadFile, hStdIn, ADDR inBuf, SIZEOF inBuf - 1, ADDR bytesRead, 0
    test  eax, eax
    jz    ReadEOF
    mov   ecx, bytesRead
    test  ecx, ecx
    jz    ReadEOF

    mov   BYTE PTR [inBuf + ecx], 0
    lea   esi, inBuf

SkipLeadSpace:
    mov   al, [esi]
    cmp   al, ' '
    je    NextLead
    cmp   al, 9                    ; '\t'
    je    NextLead
    jmp   CheckSign
NextLead:
    inc   esi
    jmp   SkipLeadSpace

CheckSign:
    xor   ebx, ebx                 ; ebx = 0 (+), 1 (-)
    mov   al, [esi]
    cmp   al, '+'
    je    ConsumeSign
    cmp   al, '-'
    jne   StartDigits
    mov   ebx, 1
ConsumeSign:
    inc   esi

StartDigits:
    xor   eax, eax                 ; parsed value
    xor   ecx, ecx                 ; digit counter

DigitLoop:
    movzx edx, BYTE PTR [esi]
    cmp   dl, 0
    je    CheckTrailEnd
    cmp   dl, 13                   ; '\r'
    je    CheckTrailEnd
    cmp   dl, 10                   ; '\n'
    je    CheckTrailEnd
    cmp   dl, ' '
    je    SkipTrailSpace
    cmp   dl, 9
    je    SkipTrailSpace

    cmp   dl, '0'
    jb    ParseError
    cmp   dl, '9'
    ja    ParseError

    sub   dl, '0'
    imul  eax, 10
    jo    ParseError
    add   eax, edx
    jo    ParseError

    inc   ecx
    inc   esi
    jmp   DigitLoop

SkipTrailSpace:
    inc   esi
    mov   dl, [esi]
    cmp   dl, ' '
    je    SkipTrailSpace
    cmp   dl, 9
    je    SkipTrailSpace
    cmp   dl, 13
    je    CheckTrailEnd
    cmp   dl, 10
    je    CheckTrailEnd
    cmp   dl, 0
    je    CheckTrailEnd
    jmp   ParseError

CheckTrailEnd:
    test  ecx, ecx
    jz    ParseError

    test  ebx, ebx
    jz    ParseSuccess
    neg   eax
    jo    ParseError

ParseSuccess:
    test  eax, eax                 ; clears OF = 0 while preserving EAX
    ret

ParseError:
    mov   al, 7Fh
    add   al, 1                    ; sets OF = 1
    ret

ReadEOF:
    invoke ExitProcess, 0
ReadInt32 ENDP

END main
; =============================================================
; SIMPLE BANKING TRANSACTION SYSTEM
; 16-bit DOS Assembly - emu8086 Compatible
;
; Features:
;   1. Create Account  (name input, sets balance to 0)
;   2. PIN Login       (default PIN: 1234, max 3 attempts)
;   3. Deposit         (overflow protection, max $9999)
;   4. Withdraw        (overdraft + daily limit $1000)
;   5. Check Balance   (shows name + balance + account info)
;   6. Transaction History (last 5 transactions)
;   7. Change PIN      (verify old, enter new, confirm new)
;   8. Exit
; =============================================================

.MODEL SMALL
.STACK 200H

.DATA

    ; ---- Account State ------------------------------------
    account_created DB 0            ; 0 = no account yet
    balance         DW 0            ; account balance
    daily_withdrawn DW 0            ; daily withdrawal tracker
    daily_limit     DW 1000         ; daily cap: $1000

    ; ---- Name Buffer (INT 21H / AH=0AH layout) ------------
    ; MUST be contiguous: [max_len][actual_len][chars...]
    name_max        DB 21
    name_len        DB 0
    name_str        DB 21 DUP(' ')

    ; ---- PIN Storage --------------------------------------
    current_pin     DB '1','2','3','4'
    pin_attempts    DB 0
    MAX_ATTEMPTS    EQU 3
    pin_match       DB 0
    input_pin       DB 4 DUP(0)
    temp_pin        DB 4 DUP(0)

    ; ---- Transaction History (5 flat slots) ---------------
    temp_num        DW 0
    hist_type0      DB 0
    hist_type1      DB 0
    hist_type2      DB 0
    hist_type3      DB 0
    hist_type4      DB 0
    hist_amt0       DW 0
    hist_amt1       DW 0
    hist_amt2       DW 0
    hist_amt3       DW 0
    hist_amt4       DW 0
    hist_count      DB 0
    hist_next       DB 0

    ; ---- Messages -----------------------------------------
    CRLF            DB 13,10,'$'

    msg_banner      DB 13,10,'============================================',13,10,'     SIMPLE BANKING TRANSACTION SYSTEM     ',13,10,'         Secure ATM Terminal               ',13,10,'============================================',13,10,'$'
    msg_create_first DB 13,10,'  Please create an account first (option 1).',13,10,'$'
    msg_no_acc      DB 13,10,'  No account! Please create one first.',13,10,'$'
    msg_already     DB 13,10,'  Account already exists!',13,10,'$'
    msg_enter_name  DB 13,10,'  Enter your full name: $'
    msg_welcome     DB 13,10,'  Account created! Welcome, $'
    msg_newline     DB 13,10,'$'

    msg_pin_prompt  DB 13,10,'  Enter 4-Digit PIN (shown as ****): $'
    msg_pin_ok      DB 13,10,'  [OK]   Login Successful! Welcome.',13,10,'$'
    msg_pin_fail    DB 13,10,'  [FAIL] Wrong PIN. Attempts left: $'
    msg_pin_locked  DB 13,10,'  [LOCK] Account LOCKED - 3 failed attempts!',13,10,'  Contact your bank administrator.',13,10,'$'

    msg_menu        DB 13,10,'--------------------------------------------',13,10,'  MAIN MENU',13,10,'--------------------------------------------',13,10,'  1. Deposit',13,10,'  2. Withdraw',13,10,'  3. Check Balance',13,10,'  4. Transaction History',13,10,'  5. Change PIN',13,10,'  6. Exit',13,10,'--------------------------------------------',13,10,'  Choose (1-6): $'

    msg_dep_prompt  DB 13,10,'  Enter deposit amount: $'
    msg_dep_ok      DB 13,10,'  [OK]   Deposit successful! New Balance: $'
    msg_dep_over    DB 13,10,'  [ERR]  Deposit rejected - overflow limit!',13,10,'$'
    msg_dep_zero    DB 13,10,'  [ERR]  Amount must be greater than zero.',13,10,'$'

    msg_wit_prompt  DB 13,10,'  Enter withdrawal amount: $'
    msg_daily_info  DB 13,10,'  Daily Used: $'
    msg_daily_of    DB '  /  Limit: $1000',13,10,'$'
    msg_wit_ok      DB 13,10,'  [OK]   Withdrawal successful! New Balance: $'
    msg_wit_nsf     DB 13,10,'  [ERR]  Insufficient funds!',13,10,'$'
    msg_wit_limit   DB 13,10,'  [ERR]  Daily withdrawal limit ($1000) exceeded!',13,10,'$'
    msg_wit_zero    DB 13,10,'  [ERR]  Amount must be greater than zero.',13,10,'$'

    msg_bal_hdr     DB 13,10,'--------------------------------------------',13,10,'  ACCOUNT BALANCE',13,10,'--------------------------------------------',13,10,'  Holder  : $'
    msg_bal_mid     DB 13,10,'  Balance : $'
    msg_bal_foot    DB 13,10,'  Type    : Savings  |  Currency: USD  |  Status: Active',13,10,'--------------------------------------------',13,10,'$'

    msg_hist_hdr    DB 13,10,'--------------------------------------------',13,10,'  TRANSACTION HISTORY (Last 5)',13,10,'--------------------------------------------',13,10,'$'
    msg_hist_none   DB '  No transactions recorded yet.',13,10,'--------------------------------------------',13,10,'$'
    msg_hist_foot   DB '--------------------------------------------',13,10,'$'
    msg_hist_dep    DB '  DEP  +$'
    msg_hist_wit    DB '  WIT  -$'

    msg_chpin_curr  DB 13,10,'  Enter Current PIN      : $'
    msg_chpin_new   DB 13,10,'  Enter New 4-Digit PIN  : $'
    msg_chpin_conf  DB 13,10,'  Confirm New PIN        : $'
    msg_chpin_ok    DB 13,10,'  [OK]   PIN changed successfully!',13,10,'$'
    msg_chpin_bad   DB 13,10,'  [ERR]  Current PIN is incorrect.',13,10,'$'
    msg_chpin_same  DB 13,10,'  [ERR]  New PIN cannot be same as current.',13,10,'$'
    msg_chpin_mism  DB 13,10,'  [ERR]  PINs do not match - try again.',13,10,'$'

    msg_invalid     DB 13,10,'  [ERR]  Invalid option. Choose 1-6.',13,10,'$'
    msg_exit        DB 13,10,'  Session ended. Thank you! Goodbye.',13,10,'$'

.CODE
MAIN PROC
    MOV AX, @DATA
    MOV DS, AX

    LEA DX, msg_banner
    CALL PRINT_STR

; =============================================================
; STEP 1 - CREATE ACCOUNT
; =============================================================
DO_CREATE:
    MOV AL, account_created
    CMP AL, 1
    JNE CREATE_NEW
    LEA DX, msg_already
    CALL PRINT_STR
    JMP LOGIN_LOOP

CREATE_NEW:
    LEA DX, msg_enter_name
    CALL PRINT_STR

    LEA DX, name_max        ; DS:DX -> [max_len][actual_len][chars...]
    MOV AH, 0AH
    INT 21H

    MOV BL, name_len        ; how many chars were typed
    MOV BH, 0
    MOV name_str[BX], '$'   ; place terminator

    MOV account_created, 1
    MOV balance, 0

    LEA DX, msg_welcome
    CALL PRINT_STR
    LEA DX, name_str
    CALL PRINT_STR
    LEA DX, msg_newline
    CALL PRINT_STR

; =============================================================
; STEP 2 - PIN LOGIN
; =============================================================
LOGIN_LOOP:
    LEA DX, msg_pin_prompt
    CALL PRINT_STR

    CALL READ_PIN
    CALL COMPARE_PIN

    CMP pin_match, 1
    JE  LOGIN_OK

    INC pin_attempts
    MOV AL, pin_attempts
    CMP AL, MAX_ATTEMPTS
    JAE ACCOUNT_LOCKED

    LEA DX, msg_pin_fail
    CALL PRINT_STR

    MOV AL, MAX_ATTEMPTS
    SUB AL, pin_attempts
    ADD AL, '0'
    MOV DL, AL
    MOV AH, 02H
    INT 21H
    CALL PRINT_CRLF
    JMP LOGIN_LOOP

ACCOUNT_LOCKED:
    LEA DX, msg_pin_locked
    CALL PRINT_STR
    JMP DO_EXIT

LOGIN_OK:
    MOV pin_attempts, 0
    LEA DX, msg_pin_ok
    CALL PRINT_STR

; =============================================================
; MAIN MENU
; =============================================================
MENU_LOOP:
    LEA DX, msg_menu
    CALL PRINT_STR

    MOV AH, 01H
    INT 21H

    CMP AL, '1'
    JE  DO_DEPOSIT
    CMP AL, '2'
    JE  DO_WITHDRAW
    CMP AL, '3'
    JE  DO_BALANCE
    CMP AL, '4'
    JE  DO_HISTORY
    CMP AL, '5'
    JE  DO_CHANGE_PIN
    CMP AL, '6'
    JE  DO_EXIT

    LEA DX, msg_invalid
    CALL PRINT_STR
    JMP MENU_LOOP

; =============================================================
; OPTION 1 - DEPOSIT
; =============================================================
DO_DEPOSIT:
    LEA DX, msg_dep_prompt
    CALL PRINT_STR
    CALL READ_NUM

    CMP AX, 0
    JE  DEP_ZERO_ERR

    MOV BX, balance
    ADD BX, AX
    JC  DEP_OVERFLOW
    CMP BX, 9999
    JA  DEP_OVERFLOW

    MOV balance, BX

    MOV AL, 'D'
    CALL SAVE_HISTORY

    LEA DX, msg_dep_ok
    CALL PRINT_STR
    MOV AX, balance
    CALL PRINT_NUM
    CALL PRINT_CRLF
    JMP MENU_LOOP

DEP_ZERO_ERR:
    LEA DX, msg_dep_zero
    CALL PRINT_STR
    JMP MENU_LOOP

DEP_OVERFLOW:
    LEA DX, msg_dep_over
    CALL PRINT_STR
    JMP MENU_LOOP

; =============================================================
; OPTION 2 - WITHDRAW
; =============================================================
DO_WITHDRAW:
    LEA DX, msg_daily_info
    CALL PRINT_STR
    MOV AX, daily_withdrawn
    CALL PRINT_NUM
    LEA DX, msg_daily_of
    CALL PRINT_STR

    LEA DX, msg_wit_prompt
    CALL PRINT_STR
    CALL READ_NUM

    CMP AX, 0
    JE  WIT_ZERO_ERR

    MOV BX, daily_withdrawn
    ADD BX, AX
    CMP BX, daily_limit
    JA  WIT_DAILY_ERR

    CMP balance, AX
    JAE WIT_OK

    LEA DX, msg_wit_nsf
    CALL PRINT_STR
    JMP MENU_LOOP

WIT_DAILY_ERR:
    LEA DX, msg_wit_limit
    CALL PRINT_STR
    JMP MENU_LOOP

WIT_ZERO_ERR:
    LEA DX, msg_wit_zero
    CALL PRINT_STR
    JMP MENU_LOOP

WIT_OK:
    SUB balance, AX
    ADD daily_withdrawn, AX

    PUSH AX
    MOV AL, 'W'
    CALL SAVE_HISTORY
    POP AX

    LEA DX, msg_wit_ok
    CALL PRINT_STR
    MOV AX, balance
    CALL PRINT_NUM
    CALL PRINT_CRLF
    JMP MENU_LOOP

; =============================================================
; OPTION 3 - CHECK BALANCE
; =============================================================
DO_BALANCE:
    LEA DX, msg_bal_hdr
    CALL PRINT_STR
    LEA DX, name_str
    CALL PRINT_STR
    LEA DX, msg_bal_mid
    CALL PRINT_STR
    MOV AX, balance
    CALL PRINT_NUM
    LEA DX, msg_bal_foot
    CALL PRINT_STR
    JMP MENU_LOOP

; =============================================================
; OPTION 4 - TRANSACTION HISTORY
; =============================================================
DO_HISTORY:
    LEA DX, msg_hist_hdr
    CALL PRINT_STR

    CMP hist_count, 0
    JE  HIST_EMPTY

    CMP hist_count, 1
    JB  HIST_DONE
    MOV BL, hist_type0
    MOV AX, hist_amt0
    CALL PRINT_HIST_ENTRY

    CMP hist_count, 2
    JB  HIST_DONE
    MOV BL, hist_type1
    MOV AX, hist_amt1
    CALL PRINT_HIST_ENTRY

    CMP hist_count, 3
    JB  HIST_DONE
    MOV BL, hist_type2
    MOV AX, hist_amt2
    CALL PRINT_HIST_ENTRY

    CMP hist_count, 4
    JB  HIST_DONE
    MOV BL, hist_type3
    MOV AX, hist_amt3
    CALL PRINT_HIST_ENTRY

    CMP hist_count, 5
    JB  HIST_DONE
    MOV BL, hist_type4
    MOV AX, hist_amt4
    CALL PRINT_HIST_ENTRY

HIST_DONE:
    LEA DX, msg_hist_foot
    CALL PRINT_STR
    JMP MENU_LOOP

HIST_EMPTY:
    LEA DX, msg_hist_none
    CALL PRINT_STR
    JMP MENU_LOOP

; =============================================================
; OPTION 5 - CHANGE PIN
; =============================================================
DO_CHANGE_PIN:
    LEA DX, msg_chpin_curr
    CALL PRINT_STR
    CALL READ_PIN
    CALL COMPARE_PIN
    CMP pin_match, 1
    JNE CHPIN_WRONG

    LEA DX, msg_chpin_new
    CALL PRINT_STR
    CALL READ_PIN

    CALL COMPARE_PIN
    CMP pin_match, 1
    JE  CHPIN_SAME

    MOV AL, input_pin[0]
    MOV temp_pin[0], AL
    MOV AL, input_pin[1]
    MOV temp_pin[1], AL
    MOV AL, input_pin[2]
    MOV temp_pin[2], AL
    MOV AL, input_pin[3]
    MOV temp_pin[3], AL

    LEA DX, msg_chpin_conf
    CALL PRINT_STR
    CALL READ_PIN

    MOV AL, input_pin[0]
    CMP AL, temp_pin[0]
    JNE CHPIN_MISM
    MOV AL, input_pin[1]
    CMP AL, temp_pin[1]
    JNE CHPIN_MISM
    MOV AL, input_pin[2]
    CMP AL, temp_pin[2]
    JNE CHPIN_MISM
    MOV AL, input_pin[3]
    CMP AL, temp_pin[3]
    JNE CHPIN_MISM

    MOV AL, temp_pin[0]
    MOV current_pin[0], AL
    MOV AL, temp_pin[1]
    MOV current_pin[1], AL
    MOV AL, temp_pin[2]
    MOV current_pin[2], AL
    MOV AL, temp_pin[3]
    MOV current_pin[3], AL

    LEA DX, msg_chpin_ok
    CALL PRINT_STR
    JMP MENU_LOOP

CHPIN_WRONG:
    LEA DX, msg_chpin_bad
    CALL PRINT_STR
    JMP MENU_LOOP

CHPIN_SAME:
    LEA DX, msg_chpin_same
    CALL PRINT_STR
    JMP MENU_LOOP

CHPIN_MISM:
    LEA DX, msg_chpin_mism
    CALL PRINT_STR
    JMP MENU_LOOP

; =============================================================
; OPTION 6 - EXIT
; =============================================================
DO_EXIT:
    LEA DX, msg_exit
    CALL PRINT_STR
    MOV AH, 4CH
    INT 21H

MAIN ENDP

; =============================================================
; PROC: PRINT_HIST_ENTRY
; Input: BL = type ('D' or 'W'), AX = amount
; =============================================================
PRINT_HIST_ENTRY PROC
    PUSH AX
    PUSH BX
    PUSH DX

    CMP BL, 'D'
    JE  PHE_DEP
    LEA DX, msg_hist_wit
    CALL PRINT_STR
    JMP PHE_AMT
PHE_DEP:
    LEA DX, msg_hist_dep
    CALL PRINT_STR
PHE_AMT:
    CALL PRINT_NUM
    CALL PRINT_CRLF

    POP DX
    POP BX
    POP AX
    RET
PRINT_HIST_ENTRY ENDP

; =============================================================
; PROC: SAVE_HISTORY
; Input: AL = type ('D'/'W'), temp_num = amount
; =============================================================
SAVE_HISTORY PROC
    PUSH AX
    PUSH BX

    MOV BL, AL
    MOV AX, temp_num
    MOV BH, hist_next

    CMP BH, 0
    JNE SH_1
    MOV hist_type0, BL
    MOV hist_amt0, AX
    JMP SH_ADV
SH_1:
    CMP BH, 1
    JNE SH_2
    MOV hist_type1, BL
    MOV hist_amt1, AX
    JMP SH_ADV
SH_2:
    CMP BH, 2
    JNE SH_3
    MOV hist_type2, BL
    MOV hist_amt2, AX
    JMP SH_ADV
SH_3:
    CMP BH, 3
    JNE SH_4
    MOV hist_type3, BL
    MOV hist_amt3, AX
    JMP SH_ADV
SH_4:
    MOV hist_type4, BL
    MOV hist_amt4, AX

SH_ADV:
    INC hist_next
    CMP hist_next, 5
    JB  SH_COUNT
    MOV hist_next, 0
SH_COUNT:
    CMP hist_count, 5
    JAE SH_DONE
    INC hist_count
SH_DONE:
    POP BX
    POP AX
    RET
SAVE_HISTORY ENDP

; =============================================================
; PROC: READ_PIN
; Reads 4 digits into input_pin, echoes '*'
; =============================================================
READ_PIN PROC
    PUSH AX
    PUSH CX
    MOV CX, 4
    MOV BX, 0
RP_LOOP:
    MOV AH, 08H
    INT 21H
    CMP AL, '0'
    JB  RP_LOOP
    CMP AL, '9'
    JA  RP_LOOP

    CMP BX, 0
    JNE RP_1
    MOV input_pin[0], AL
    JMP RP_ECHO
RP_1:
    CMP BX, 1
    JNE RP_2
    MOV input_pin[1], AL
    JMP RP_ECHO
RP_2:
    CMP BX, 2
    JNE RP_3
    MOV input_pin[2], AL
    JMP RP_ECHO
RP_3:
    MOV input_pin[3], AL
RP_ECHO:
    MOV DL, '*'
    MOV AH, 02H
    INT 21H
    INC BX
    LOOP RP_LOOP
    CALL PRINT_CRLF
    POP CX
    POP AX
    RET
READ_PIN ENDP

; =============================================================
; PROC: COMPARE_PIN
; Compares input_pin vs current_pin. Sets pin_match.
; =============================================================
COMPARE_PIN PROC
    PUSH AX
    MOV pin_match, 0
    MOV AL, input_pin[0]
    CMP AL, current_pin[0]
    JNE CP_DONE
    MOV AL, input_pin[1]
    CMP AL, current_pin[1]
    JNE CP_DONE
    MOV AL, input_pin[2]
    CMP AL, current_pin[2]
    JNE CP_DONE
    MOV AL, input_pin[3]
    CMP AL, current_pin[3]
    JNE CP_DONE
    MOV pin_match, 1
CP_DONE:
    POP AX
    RET
COMPARE_PIN ENDP

; =============================================================
; PROC: PRINT_STR
; Input: DX = address of '$'-terminated string
; =============================================================
PRINT_STR PROC
    PUSH AX
    MOV AH, 09H
    INT 21H
    POP AX
    RET
PRINT_STR ENDP

; =============================================================
; PROC: PRINT_CRLF
; =============================================================
PRINT_CRLF PROC
    PUSH AX
    PUSH DX
    LEA DX, CRLF
    MOV AH, 09H
    INT 21H
    POP DX
    POP AX
    RET
PRINT_CRLF ENDP

; =============================================================
; PROC: READ_NUM
; Reads decimal number. Supports Backspace. Returns AX.
; Also stores result in temp_num for SAVE_HISTORY.
; =============================================================
READ_NUM PROC
    PUSH BX
    PUSH CX
    PUSH DX
    XOR BX, BX
RNN_LOOP:
    MOV AH, 01H
    INT 21H
    CMP AL, 13
    JE  RNN_DONE
    CMP AL, 8
    JE  RNN_BACK
    CMP AL, '0'
    JB  RNN_LOOP
    CMP AL, '9'
    JA  RNN_LOOP
    SUB AL, '0'
    MOV CL, AL
    MOV AX, BX
    MOV DX, 10
    MUL DX
    XOR CH, CH
    ADD AX, CX
    MOV BX, AX
    JMP RNN_LOOP
RNN_BACK:
    CMP BX, 0
    JE  RNN_LOOP
    MOV AX, BX
    XOR DX, DX
    MOV CX, 10
    DIV CX
    MOV BX, AX
    MOV DL, 8
    MOV AH, 02H
    INT 21H
    MOV DL, ' '
    INT 21H
    MOV DL, 8
    INT 21H
    JMP RNN_LOOP
RNN_DONE:
    MOV AX, BX
    MOV temp_num, AX
    POP DX
    POP CX
    POP BX
    RET
READ_NUM ENDP

; =============================================================
; PROC: PRINT_NUM
; Input: AX = unsigned 16-bit value to print
; =============================================================
PRINT_NUM PROC
    PUSH AX
    PUSH BX
    PUSH CX
    PUSH DX
    MOV CX, 0
    MOV BX, 10
    CMP AX, 0
    JNE PN_DIV
    MOV DL, '0'
    MOV AH, 02H
    INT 21H
    JMP PN_EXIT
PN_DIV:
    CMP AX, 0
    JE  PN_PRT
    XOR DX, DX
    DIV BX
    ADD DL, '0'
    PUSH DX
    INC CX
    JMP PN_DIV
PN_PRT:
    POP DX
    MOV AH, 02H
    INT 21H
    LOOP PN_PRT
PN_EXIT:
    POP DX
    POP CX
    POP BX
    POP AX
    RET
PRINT_NUM ENDP

END MAIN

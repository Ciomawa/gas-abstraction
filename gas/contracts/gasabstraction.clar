;; STX Gas Abstraction Layer
;; Enables relayer-based transaction fees for improved user onboarding

(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INSUFFICIENT_BALANCE (err u101))
(define-constant ERR_INVALID_RELAYER (err u102))
(define-constant ERR_INVALID_AMOUNT (err u103))
(define-constant ERR_RELAYER_NOT_FOUND (err u104))
(define-constant ERR_USER_NOT_FOUND (err u105))

;; Data structures
(define-map relayers principal {
    balance: uint,
    fee-rate: uint,
    active: bool,
    total-transactions: uint
})

(define-map user-credits principal {
    balance: uint,
    sponsor: (optional principal)
})

(define-map transaction-history uint {
    user: principal,
    relayer: principal,
    amount: uint,
    fee: uint,
    block-height: uint
})

(define-data-var next-tx-id uint u1)
(define-data-var protocol-fee-rate uint u50) ;; 0.5% in basis points

;; Register a new relayer
(define-public (register-relayer (fee-rate uint))
    (let ((relayer tx-sender))
        (asserts! (> fee-rate u0) ERR_INVALID_AMOUNT)
        (asserts! (<= fee-rate u1000) ERR_INVALID_AMOUNT) ;; Max 10% fee
        (map-set relayers relayer {
            balance: u0,
            fee-rate: fee-rate,
            active: true,
            total-transactions: u0
        })
        (ok true)
    )
)

;; Deposit STX to relayer balance
(define-public (deposit-to-relayer (amount uint))
    (let ((relayer tx-sender))
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (asserts! (is-some (map-get? relayers relayer)) ERR_RELAYER_NOT_FOUND)
        
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
        
        (map-set relayers relayer 
            (merge (unwrap-panic (map-get? relayers relayer))
                   { balance: (+ (get balance (unwrap-panic (map-get? relayers relayer))) amount) }))
        (ok amount)
    )
)

;; Sponsor a user with credits
(define-public (sponsor-user (user principal) (amount uint))
    (let ((sponsor tx-sender)
          (current-credits (default-to { balance: u0, sponsor: none } (map-get? user-credits user))))
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (asserts! (<= amount u100000000) ERR_INVALID_AMOUNT) ;; Max 100M STX per sponsorship
        ;; Check for overflow
        (asserts! (>= (+ (get balance current-credits) amount) (get balance current-credits)) ERR_INVALID_AMOUNT)
        
        (try! (stx-transfer? amount sponsor (as-contract tx-sender)))
        
        (map-set user-credits user {
            balance: (+ (get balance current-credits) amount),
            sponsor: (some sponsor)
        })
        (ok amount)
    )
)

;; Execute transaction on behalf of user
(define-public (execute-sponsored-transaction (user principal) (amount uint) (recipient principal))
    (let ((relayer tx-sender)
          (relayer-data (unwrap! (map-get? relayers relayer) ERR_RELAYER_NOT_FOUND))
          (user-data (unwrap! (map-get? user-credits user) ERR_USER_NOT_FOUND))
          (fee (/ (* amount (get fee-rate relayer-data)) u10000))
          (protocol-fee (/ (* fee (var-get protocol-fee-rate)) u10000))
          (net-fee (- fee protocol-fee))
          (total-cost (+ amount fee))
          (tx-id (var-get next-tx-id)))
        
        ;; Input validation
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (asserts! (<= amount u50000000) ERR_INVALID_AMOUNT) ;; Max 50M STX per transaction
        (asserts! (not (is-eq user recipient)) ERR_INVALID_AMOUNT) ;; Prevent self-transfers
        
        (asserts! (get active relayer-data) ERR_INVALID_RELAYER)
        (asserts! (>= (get balance user-data) total-cost) ERR_INSUFFICIENT_BALANCE)
        (asserts! (>= (get balance relayer-data) amount) ERR_INSUFFICIENT_BALANCE)
        
        ;; Transfer amount to recipient
        (try! (as-contract (stx-transfer? amount tx-sender recipient)))
        
        ;; Update user credits
        (map-set user-credits user 
            (merge user-data { balance: (- (get balance user-data) total-cost) }))
        
        ;; Update relayer balance and stats
        (map-set relayers relayer 
            (merge relayer-data { 
                balance: (+ (- (get balance relayer-data) amount) net-fee),
                total-transactions: (+ (get total-transactions relayer-data) u1)
            }))
        
        ;; Record transaction
        (map-set transaction-history tx-id {
            user: user,
            relayer: relayer,
            amount: amount,
            fee: fee,
            block-height: stacks-block-height
        })
        
        (var-set next-tx-id (+ tx-id u1))
        (ok tx-id)
    )
)

;; Withdraw relayer earnings
(define-public (withdraw-relayer-balance (amount uint))
    (let ((relayer tx-sender)
          (relayer-data (unwrap! (map-get? relayers relayer) ERR_RELAYER_NOT_FOUND)))
        (asserts! (>= (get balance relayer-data) amount) ERR_INSUFFICIENT_BALANCE)
        
        (try! (as-contract (stx-transfer? amount tx-sender relayer)))
        
        (map-set relayers relayer 
            (merge relayer-data { balance: (- (get balance relayer-data) amount) }))
        (ok amount)
    )
)

;; Toggle relayer active status
(define-public (toggle-relayer-status)
    (let ((relayer tx-sender)
          (relayer-data (unwrap! (map-get? relayers relayer) ERR_RELAYER_NOT_FOUND)))
        (map-set relayers relayer 
            (merge relayer-data { active: (not (get active relayer-data)) }))
        (ok (not (get active relayer-data)))
    )
)

;; Admin function to update protocol fee
(define-public (update-protocol-fee (new-fee uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (<= new-fee u500) ERR_INVALID_AMOUNT) ;; Max 5%
        (var-set protocol-fee-rate new-fee)
        (ok new-fee)
    )
)

;; Read-only functions
(define-read-only (get-relayer-info (relayer principal))
    (map-get? relayers relayer)
)

(define-read-only (get-user-credits (user principal))
    (map-get? user-credits user)
)

(define-read-only (get-transaction (tx-id uint))
    (map-get? transaction-history tx-id)
)

(define-read-only (get-protocol-fee-rate)
    (var-get protocol-fee-rate)
)

(define-read-only (calculate-fee (amount uint) (relayer principal))
    (match (map-get? relayers relayer)
        relayer-data (/ (* amount (get fee-rate relayer-data)) u10000)
        u0
    )
)

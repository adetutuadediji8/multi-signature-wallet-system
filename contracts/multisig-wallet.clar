;; Multi-Signature Wallet Smart Contract
;; A secure, decentralized wallet system requiring multiple signatures for transaction execution

;; Constants
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-WALLET-NOT-FOUND (err u101))
(define-constant ERR-INSUFFICIENT-SIGNATURES (err u102))
(define-constant ERR-INVALID-THRESHOLD (err u103))
(define-constant ERR-ALREADY-OWNER (err u104))
(define-constant ERR-NOT-OWNER (err u105))
(define-constant ERR-CANNOT-REMOVE-SELF (err u106))
(define-constant ERR-TRANSACTION-NOT-FOUND (err u107))
(define-constant ERR-TRANSACTION-ALREADY-EXECUTED (err u108))
(define-constant ERR-INSUFFICIENT-BALANCE (err u109))
(define-constant ERR-INVALID-AMOUNT (err u110))
(define-constant ERR-MAX-OWNERS-EXCEEDED (err u111))
(define-constant ERR-MIN-OWNERS-REQUIRED (err u112))

;; Maximum number of owners allowed
(define-constant MAX-OWNERS u10)
(define-constant MIN-OWNERS u1)
(define-constant MAX-THRESHOLD u10)

;; Data Variables
(define-data-var wallet-count uint u0)
(define-data-var transaction-count uint u0)

;; Data Maps
;; Wallet storage with comprehensive metadata
(define-map wallets 
    uint 
    {
        owners: (list 10 principal),
        signature-threshold: uint,
        transaction-count: uint,
        balance: uint,
        created-at: uint,
        is-active: bool,
        creator: principal
    }
)

;; Track ownership relationships
(define-map wallet-owners { wallet-id: uint, owner: principal } bool)

;; Transaction proposals storage
(define-map transactions 
    uint 
    {
        wallet-id: uint,
        to: principal,
        amount: uint,
        memo: (string-ascii 256),
        approvals: uint,
        executed: bool,
        created-at: uint,
        created-by: principal,
        expires-at: uint
    }
)

;; Track transaction approvals
(define-map transaction-approvals { transaction-id: uint, approver: principal } bool)

;; Public Functions

;; Create a new multi-signature wallet
(define-public (create-wallet (owners (list 10 principal)) (signature-threshold uint))
    (let 
        (
            (wallet-id (+ (var-get wallet-count) u1))
            (owner-count (len owners))
            (current-block block-height)
        )
        ;; Validate parameters
        (asserts! (>= owner-count MIN-OWNERS) ERR-MIN-OWNERS-REQUIRED)
        (asserts! (<= owner-count MAX-OWNERS) ERR-MAX-OWNERS-EXCEEDED)
        (asserts! (>= signature-threshold u1) ERR-INVALID-THRESHOLD)
        (asserts! (<= signature-threshold owner-count) ERR-INVALID-THRESHOLD)
        (asserts! (<= signature-threshold MAX-THRESHOLD) ERR-INVALID-THRESHOLD)
        
        ;; Create wallet
        (map-set wallets wallet-id {
            owners: owners,
            signature-threshold: signature-threshold,
            transaction-count: u0,
            balance: u0,
            created-at: current-block,
            is-active: true,
            creator: tx-sender
        })
        
        ;; Set owner relationships individually (simplified approach)
        (let 
            (
                (owner1 (default-to tx-sender (element-at owners u0)))
                (owner2 (element-at owners u1))
                (owner3 (element-at owners u2))
            )
            ;; Set first owner (always exists)
            (map-set wallet-owners { wallet-id: wallet-id, owner: owner1 } true)
            ;; Set second owner if exists
            (match owner2 owner (map-set wallet-owners { wallet-id: wallet-id, owner: owner } true) false)
            ;; Set third owner if exists  
            (match owner3 owner (map-set wallet-owners { wallet-id: wallet-id, owner: owner } true) false)
        )
        
        ;; Update wallet counter
        (var-set wallet-count wallet-id)
        
        ;; Emit event
        (print {
            event: "wallet-created",
            wallet-id: wallet-id,
            owners: owners,
            threshold: signature-threshold,
            creator: tx-sender,
            block: current-block
        })
        
        (ok wallet-id)
    )
)

;; Deposit STX to the wallet
(define-public (deposit (wallet-id uint) (amount uint))
    (let 
        (
            (wallet-data (unwrap! (map-get? wallets wallet-id) ERR-WALLET-NOT-FOUND))
            (current-balance (get balance wallet-data))
        )
        ;; Validate wallet is active
        (asserts! (get is-active wallet-data) ERR-NOT-AUTHORIZED)
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        
        ;; Transfer STX from sender to contract
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
        
        ;; Update wallet balance
        (map-set wallets wallet-id 
            (merge wallet-data { balance: (+ current-balance amount) })
        )
        
        ;; Emit event
        (print {
            event: "deposit",
            wallet-id: wallet-id,
            amount: amount,
            depositor: tx-sender,
            new-balance: (+ current-balance amount),
            block: block-height
        })
        
        (ok true)
    )
)

;; Propose a new transaction
(define-public (propose-transaction (wallet-id uint) (to principal) (amount uint) (memo (string-ascii 256)))
    (let 
        (
            (wallet-data (unwrap! (map-get? wallets wallet-id) ERR-WALLET-NOT-FOUND))
            (transaction-id (+ (var-get transaction-count) u1))
            (current-block block-height)
            (expires-at (+ current-block u1008)) ;; 7 days expiry
        )
        ;; Validate caller is an owner
        (asserts! (is-wallet-owner wallet-id tx-sender) ERR-NOT-OWNER)
        ;; Validate wallet is active
        (asserts! (get is-active wallet-data) ERR-NOT-AUTHORIZED)
        ;; Validate amount
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (asserts! (<= amount (get balance wallet-data)) ERR-INSUFFICIENT-BALANCE)
        
        ;; Create transaction proposal
        (map-set transactions transaction-id {
            wallet-id: wallet-id,
            to: to,
            amount: amount,
            memo: memo,
            approvals: u1, ;; Creator automatically approves
            executed: false,
            created-at: current-block,
            created-by: tx-sender,
            expires-at: expires-at
        })
        
        ;; Record creator's approval
        (map-set transaction-approvals { transaction-id: transaction-id, approver: tx-sender } true)
        
        ;; Update transaction counter
        (var-set transaction-count transaction-id)
        
        ;; Emit event
        (print {
            event: "transaction-proposed",
            transaction-id: transaction-id,
            wallet-id: wallet-id,
            to: to,
            amount: amount,
            memo: memo,
            proposer: tx-sender,
            expires-at: expires-at,
            block: current-block
        })
        
        (ok transaction-id)
    )
)

;; Approve a transaction
(define-public (approve-transaction (transaction-id uint))
    (let 
        (
            (transaction-data (unwrap! (map-get? transactions transaction-id) ERR-TRANSACTION-NOT-FOUND))
            (wallet-id (get wallet-id transaction-data))
            (wallet-data (unwrap! (map-get? wallets wallet-id) ERR-WALLET-NOT-FOUND))
            (has-approved (default-to false (map-get? transaction-approvals { transaction-id: transaction-id, approver: tx-sender })))
            (current-approvals (get approvals transaction-data))
        )
        ;; Validate transaction not expired
        (asserts! (< block-height (get expires-at transaction-data)) ERR-NOT-AUTHORIZED)
        ;; Validate transaction not executed
        (asserts! (not (get executed transaction-data)) ERR-TRANSACTION-ALREADY-EXECUTED)
        ;; Validate caller is owner
        (asserts! (is-wallet-owner wallet-id tx-sender) ERR-NOT-OWNER)
        ;; Validate hasn't already approved
        (asserts! (not has-approved) ERR-NOT-AUTHORIZED)
        
        ;; Record approval
        (map-set transaction-approvals { transaction-id: transaction-id, approver: tx-sender } true)
        
        ;; Update approval count
        (map-set transactions transaction-id 
            (merge transaction-data { approvals: (+ current-approvals u1) })
        )
        
        ;; Emit event
        (print {
            event: "transaction-approved",
            transaction-id: transaction-id,
            wallet-id: wallet-id,
            approver: tx-sender,
            total-approvals: (+ current-approvals u1),
            required-approvals: (get signature-threshold wallet-data),
            block: block-height
        })
        
        (ok true)
    )
)

;; Execute an approved transaction
(define-public (execute-transaction (transaction-id uint))
    (let 
        (
            (transaction-data (unwrap! (map-get? transactions transaction-id) ERR-TRANSACTION-NOT-FOUND))
            (wallet-id (get wallet-id transaction-data))
            (wallet-data (unwrap! (map-get? wallets wallet-id) ERR-WALLET-NOT-FOUND))
            (to (get to transaction-data))
            (amount (get amount transaction-data))
            (current-balance (get balance wallet-data))
        )
        ;; Validate transaction not expired
        (asserts! (< block-height (get expires-at transaction-data)) ERR-NOT-AUTHORIZED)
        ;; Validate transaction not already executed
        (asserts! (not (get executed transaction-data)) ERR-TRANSACTION-ALREADY-EXECUTED)
        ;; Validate sufficient approvals
        (asserts! (>= (get approvals transaction-data) (get signature-threshold wallet-data)) ERR-INSUFFICIENT-SIGNATURES)
        ;; Validate sufficient balance
        (asserts! (>= current-balance amount) ERR-INSUFFICIENT-BALANCE)
        ;; Validate caller is owner
        (asserts! (is-wallet-owner wallet-id tx-sender) ERR-NOT-OWNER)
        
        ;; Execute the transfer
        (try! (as-contract (stx-transfer? amount tx-sender to)))
        
        ;; Update transaction as executed
        (map-set transactions transaction-id 
            (merge transaction-data { executed: true })
        )
        
        ;; Update wallet balance
        (map-set wallets wallet-id 
            (merge wallet-data { 
                balance: (- current-balance amount),
                transaction-count: (+ (get transaction-count wallet-data) u1)
            })
        )
        
        ;; Emit event
        (print {
            event: "transaction-executed",
            transaction-id: transaction-id,
            wallet-id: wallet-id,
            to: to,
            amount: amount,
            executed-by: tx-sender,
            new-balance: (- current-balance amount),
            block: block-height
        })
        
        (ok true)
    )
)

;; Add a new owner to the wallet
(define-public (add-owner (wallet-id uint) (new-owner principal))
    (let 
        (
            (wallet-data (unwrap! (map-get? wallets wallet-id) ERR-WALLET-NOT-FOUND))
            (current-owners (get owners wallet-data))
            (owner-count (len current-owners))
        )
        ;; Validate caller is owner
        (asserts! (is-wallet-owner wallet-id tx-sender) ERR-NOT-OWNER)
        ;; Validate new owner is not already an owner
        (asserts! (not (is-wallet-owner wallet-id new-owner)) ERR-ALREADY-OWNER)
        ;; Validate max owners not exceeded
        (asserts! (< owner-count MAX-OWNERS) ERR-MAX-OWNERS-EXCEEDED)
        
        ;; Add new owner to the list
        (let ((updated-owners (unwrap! (as-max-len? (append current-owners new-owner) u10) ERR-MAX-OWNERS-EXCEEDED)))
            ;; Update wallet data
            (map-set wallets wallet-id 
                (merge wallet-data { owners: updated-owners })
            )
            
            ;; Set owner relationship
            (map-set wallet-owners { wallet-id: wallet-id, owner: new-owner } true)
            
            ;; Emit event
            (print {
                event: "owner-added",
                wallet-id: wallet-id,
                new-owner: new-owner,
                added-by: tx-sender,
                total-owners: (+ owner-count u1),
                block: block-height
            })
            
            (ok true)
        )
    )
)

;; Update signature threshold
(define-public (update-threshold (wallet-id uint) (new-threshold uint))
    (let 
        (
            (wallet-data (unwrap! (map-get? wallets wallet-id) ERR-WALLET-NOT-FOUND))
            (owner-count (len (get owners wallet-data)))
        )
        ;; Validate caller is owner
        (asserts! (is-wallet-owner wallet-id tx-sender) ERR-NOT-OWNER)
        ;; Validate new threshold
        (asserts! (>= new-threshold u1) ERR-INVALID-THRESHOLD)
        (asserts! (<= new-threshold owner-count) ERR-INVALID-THRESHOLD)
        (asserts! (<= new-threshold MAX-THRESHOLD) ERR-INVALID-THRESHOLD)
        
        ;; Update threshold
        (map-set wallets wallet-id 
            (merge wallet-data { signature-threshold: new-threshold })
        )
        
        ;; Emit event
        (print {
            event: "threshold-updated",
            wallet-id: wallet-id,
            old-threshold: (get signature-threshold wallet-data),
            new-threshold: new-threshold,
            updated-by: tx-sender,
            block: block-height
        })
        
        (ok true)
    )
)

;; Emergency deactivate wallet
(define-public (emergency-deactivate (wallet-id uint))
    (let 
        (
            (wallet-data (unwrap! (map-get? wallets wallet-id) ERR-WALLET-NOT-FOUND))
        )
        ;; Only wallet creator can deactivate
        (asserts! (is-eq tx-sender (get creator wallet-data)) ERR-NOT-AUTHORIZED)
        
        ;; Deactivate wallet
        (map-set wallets wallet-id 
            (merge wallet-data { is-active: false })
        )
        
        ;; Emit event
        (print {
            event: "wallet-deactivated",
            wallet-id: wallet-id,
            deactivated-by: tx-sender,
            block: block-height
        })
        
        (ok true)
    )
)

;; Read-only Functions

;; Check if a principal is an owner of a wallet
(define-read-only (is-wallet-owner (wallet-id uint) (owner principal))
    (default-to false (map-get? wallet-owners { wallet-id: wallet-id, owner: owner }))
)

;; Get wallet information
(define-read-only (get-wallet (wallet-id uint))
    (map-get? wallets wallet-id)
)

;; Get transaction information
(define-read-only (get-transaction (transaction-id uint))
    (map-get? transactions transaction-id)
)

;; Check if user has approved a transaction
(define-read-only (has-approved-transaction (transaction-id uint) (approver principal))
    (default-to false (map-get? transaction-approvals { transaction-id: transaction-id, approver: approver }))
)

;; Get wallet count
(define-read-only (get-wallet-count)
    (var-get wallet-count)
)

;; Get transaction count
(define-read-only (get-transaction-count)
    (var-get transaction-count)
)

;; Get wallet balance
(define-read-only (get-wallet-balance (wallet-id uint))
    (match (map-get? wallets wallet-id)
        wallet-data (ok (get balance wallet-data))
        ERR-WALLET-NOT-FOUND
    )
)

;; Check if transaction is executable
(define-read-only (is-transaction-executable (transaction-id uint))
    (match (map-get? transactions transaction-id)
        transaction-data 
            (match (map-get? wallets (get wallet-id transaction-data))
                wallet-data 
                    (and 
                        (not (get executed transaction-data))
                        (< block-height (get expires-at transaction-data))
                        (>= (get approvals transaction-data) (get signature-threshold wallet-data))
                        (>= (get balance wallet-data) (get amount transaction-data))
                    )
                false
            )
        false
    )
)

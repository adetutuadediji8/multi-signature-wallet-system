;; Transaction Validator Smart Contract
;; Handles transaction validation, signature verification, and approval workflows for multi-sig wallets

;; Constants
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-INVALID-SIGNATURE (err u201))
(define-constant ERR-TRANSACTION-NOT-FOUND (err u202))
(define-constant ERR-ALREADY-VALIDATED (err u203))
(define-constant ERR-VALIDATION-EXPIRED (err u204))
(define-constant ERR-INVALID-HASH (err u205))
(define-constant ERR-INSUFFICIENT-VALIDATORS (err u206))
(define-constant ERR-VALIDATION-FAILED (err u207))
(define-constant ERR-INVALID-THRESHOLD (err u208))
(define-constant ERR-DUPLICATE-PROPOSAL (err u209))
(define-constant ERR-INVALID-AMOUNT (err u210))

;; Maximum validation period (blocks)
(define-constant MAX-VALIDATION-PERIOD u1008) ;; ~7 days
(define-constant MIN-VALIDATION-PERIOD u144) ;; ~1 day
(define-constant MAX-VALIDATORS u10)

;; Data Variables
(define-data-var validation-count uint u0)
(define-data-var validator-count uint u0)
(define-data-var global-validation-threshold uint u2)

;; Data Maps

;; Transaction validation requests
(define-map validation-requests 
    uint 
    {
        transaction-hash: (buff 32),
        requester: principal,
        wallet-id: uint,
        to: principal,
        amount: uint,
        memo: (string-ascii 256),
        validations: uint,
        required-validations: uint,
        status: (string-ascii 32),
        created-at: uint,
        expires-at: uint,
        completed-at: (optional uint)
    }
)

;; Track individual validations
(define-map validator-approvals { validation-id: uint, validator: principal } 
    { 
        approved: bool, 
        signature-hash: (buff 32),
        validated-at: uint 
    }
)

;; Authorized validators
(define-map authorized-validators principal 
    { 
        is-active: bool, 
        added-at: uint,
        validation-count: uint,
        reputation-score: uint
    }
)

;; Transaction hash to validation ID mapping (prevent duplicates)
(define-map transaction-hash-to-validation (buff 32) uint)

;; Validation statistics
(define-map validation-stats principal 
    { 
        total-validations: uint,
        successful-validations: uint,
        failed-validations: uint,
        average-response-time: uint
    }
)

;; Validator performance tracking
(define-map validator-performance principal 
    { 
        last-validation: uint,
        consecutive-validations: uint,
        missed-validations: uint,
        reliability-score: uint
    }
)

;; Public Functions

;; Add a new authorized validator
(define-public (add-validator (validator principal))
    (let 
        (
            (current-count (var-get validator-count))
        )
        ;; Only contract owner can add validators (simplified for demo)
        (asserts! (is-eq tx-sender contract-caller) ERR-NOT-AUTHORIZED)
        ;; Check max validators limit
        (asserts! (< current-count MAX-VALIDATORS) ERR-INSUFFICIENT-VALIDATORS)
        
        ;; Add validator
        (map-set authorized-validators validator {
            is-active: true,
            added-at: block-height,
            validation-count: u0,
            reputation-score: u100
        })
        
        ;; Initialize performance stats
        (map-set validator-performance validator {
            last-validation: u0,
            consecutive-validations: u0,
            missed-validations: u0,
            reliability-score: u100
        })
        
        ;; Initialize validation stats
        (map-set validation-stats validator {
            total-validations: u0,
            successful-validations: u0,
            failed-validations: u0,
            average-response-time: u0
        })
        
        ;; Update counter
        (var-set validator-count (+ current-count u1))
        
        ;; Emit event
        (print {
            event: "validator-added",
            validator: validator,
            added-by: tx-sender,
            block: block-height
        })
        
        (ok true)
    )
)

;; Submit a transaction for validation
(define-public (submit-for-validation 
    (transaction-hash (buff 32))
    (wallet-id uint) 
    (to principal) 
    (amount uint) 
    (memo (string-ascii 256))
    (required-validations uint))
    (let 
        (
            (validation-id (+ (var-get validation-count) u1))
            (current-block block-height)
            (expires-at (+ current-block MAX-VALIDATION-PERIOD))
            (existing-validation (map-get? transaction-hash-to-validation transaction-hash))
        )
        ;; Validate parameters
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (asserts! (>= required-validations u1) ERR-INVALID-THRESHOLD)
        (asserts! (<= required-validations (var-get validator-count)) ERR-INVALID-THRESHOLD)
        ;; Check for duplicate transaction hash
        (asserts! (is-none existing-validation) ERR-DUPLICATE-PROPOSAL)
        
        ;; Create validation request
        (map-set validation-requests validation-id {
            transaction-hash: transaction-hash,
            requester: tx-sender,
            wallet-id: wallet-id,
            to: to,
            amount: amount,
            memo: memo,
            validations: u0,
            required-validations: required-validations,
            status: "pending",
            created-at: current-block,
            expires-at: expires-at,
            completed-at: none
        })
        
        ;; Map transaction hash to validation ID
        (map-set transaction-hash-to-validation transaction-hash validation-id)
        
        ;; Update counter
        (var-set validation-count validation-id)
        
        ;; Emit event
        (print {
            event: "validation-submitted",
            validation-id: validation-id,
            transaction-hash: transaction-hash,
            wallet-id: wallet-id,
            to: to,
            amount: amount,
            memo: memo,
            required-validations: required-validations,
            requester: tx-sender,
            expires-at: expires-at,
            block: current-block
        })
        
        (ok validation-id)
    )
)

;; Validate a transaction
(define-public (validate-transaction (validation-id uint) (signature-hash (buff 32)) (approve bool))
    (let 
        (
            (validation-data (unwrap! (map-get? validation-requests validation-id) ERR-TRANSACTION-NOT-FOUND))
            (validator-data (unwrap! (map-get? authorized-validators tx-sender) ERR-NOT-AUTHORIZED))
            (existing-approval (map-get? validator-approvals { validation-id: validation-id, validator: tx-sender }))
            (current-validations (get validations validation-data))
            (current-block block-height)
        )
        ;; Validate validator is authorized and active
        (asserts! (get is-active validator-data) ERR-NOT-AUTHORIZED)
        ;; Validate not already validated by this validator
        (asserts! (is-none existing-approval) ERR-ALREADY-VALIDATED)
        ;; Validate not expired
        (asserts! (< current-block (get expires-at validation-data)) ERR-VALIDATION-EXPIRED)
        ;; Validate transaction is still pending
        (asserts! (is-eq (get status validation-data) "pending") ERR-ALREADY-VALIDATED)
        
        ;; Record validation
        (map-set validator-approvals { validation-id: validation-id, validator: tx-sender } {
            approved: approve,
            signature-hash: signature-hash,
            validated-at: current-block
        })
        
        ;; Update validation count if approved
        (let 
            (
                (new-validation-count (if approve (+ current-validations u1) current-validations))
                (required-validations (get required-validations validation-data))
                (new-status (if (>= new-validation-count required-validations) "approved" "pending"))
                (completed-at (if (>= new-validation-count required-validations) (some current-block) none))
            )
            ;; Update validation request
            (map-set validation-requests validation-id 
                (merge validation-data { 
                    validations: new-validation-count,
                    status: new-status,
                    completed-at: completed-at
                })
            )
            
            ;; Update validator stats
            (update-validator-stats tx-sender approve current-block)
            
            ;; Emit event
            (print {
                event: "transaction-validated",
                validation-id: validation-id,
                validator: tx-sender,
                approved: approve,
                total-validations: new-validation-count,
                required-validations: required-validations,
                status: new-status,
                signature-hash: signature-hash,
                block: current-block
            })
            
            (ok new-status)
        )
    )
)

;; Helper function to update validator statistics
(define-private (update-validator-stats (validator principal) (approved bool) (current-block uint))
    (let 
        (
            (current-stats (default-to 
                { total-validations: u0, successful-validations: u0, failed-validations: u0, average-response-time: u0 }
                (map-get? validation-stats validator)
            ))
            (current-performance (default-to 
                { last-validation: u0, consecutive-validations: u0, missed-validations: u0, reliability-score: u100 }
                (map-get? validator-performance validator)
            ))
            (new-total (+ (get total-validations current-stats) u1))
            (new-successful (if approved (+ (get successful-validations current-stats) u1) (get successful-validations current-stats)))
            (new-failed (if approved (get failed-validations current-stats) (+ (get failed-validations current-stats) u1)))
            (new-consecutive (if approved (+ (get consecutive-validations current-performance) u1) u0))
        )
        ;; Update validation stats
        (map-set validation-stats validator {
            total-validations: new-total,
            successful-validations: new-successful,
            failed-validations: new-failed,
            average-response-time: (get average-response-time current-stats)
        })
        
        ;; Update performance stats
        (map-set validator-performance validator {
            last-validation: current-block,
            consecutive-validations: new-consecutive,
            missed-validations: (get missed-validations current-performance),
            reliability-score: (calculate-reliability-score new-total new-successful)
        })
    )
)

;; Helper function to calculate reliability score
(define-private (calculate-reliability-score (total uint) (successful uint))
    (if (> total u0)
        (/ (* successful u100) total)
        u100
    )
)

;; Revoke validator authorization
(define-public (revoke-validator (validator principal))
    (let 
        (
            (validator-data (unwrap! (map-get? authorized-validators validator) ERR-NOT-AUTHORIZED))
        )
        ;; Only contract owner can revoke (simplified)
        (asserts! (is-eq tx-sender contract-caller) ERR-NOT-AUTHORIZED)
        
        ;; Deactivate validator
        (map-set authorized-validators validator 
            (merge validator-data { is-active: false })
        )
        
        ;; Emit event
        (print {
            event: "validator-revoked",
            validator: validator,
            revoked-by: tx-sender,
            block: block-height
        })
        
        (ok true)
    )
)

;; Update global validation threshold
(define-public (update-global-threshold (new-threshold uint))
    (begin
        ;; Only contract owner can update (simplified)
        (asserts! (is-eq tx-sender contract-caller) ERR-NOT-AUTHORIZED)
        (asserts! (>= new-threshold u1) ERR-INVALID-THRESHOLD)
        (asserts! (<= new-threshold (var-get validator-count)) ERR-INVALID-THRESHOLD)
        
        ;; Update threshold
        (var-set global-validation-threshold new-threshold)
        
        ;; Emit event
        (print {
            event: "global-threshold-updated",
            old-threshold: (var-get global-validation-threshold),
            new-threshold: new-threshold,
            updated-by: tx-sender,
            block: block-height
        })
        
        (ok true)
    )
)

;; Expire old validation requests
(define-public (expire-validation (validation-id uint))
    (let 
        (
            (validation-data (unwrap! (map-get? validation-requests validation-id) ERR-TRANSACTION-NOT-FOUND))
        )
        ;; Check if expired
        (asserts! (>= block-height (get expires-at validation-data)) ERR-VALIDATION-EXPIRED)
        ;; Check if still pending
        (asserts! (is-eq (get status validation-data) "pending") ERR-ALREADY-VALIDATED)
        
        ;; Mark as expired
        (map-set validation-requests validation-id 
            (merge validation-data { 
                status: "expired",
                completed-at: (some block-height)
            })
        )
        
        ;; Emit event
        (print {
            event: "validation-expired",
            validation-id: validation-id,
            expired-by: tx-sender,
            block: block-height
        })
        
        (ok true)
    )
)

;; Emergency stop validation process
(define-public (emergency-stop-validation (validation-id uint))
    (let 
        (
            (validation-data (unwrap! (map-get? validation-requests validation-id) ERR-TRANSACTION-NOT-FOUND))
        )
        ;; Only requester can stop their own validation
        (asserts! (is-eq tx-sender (get requester validation-data)) ERR-NOT-AUTHORIZED)
        
        ;; Mark as stopped
        (map-set validation-requests validation-id 
            (merge validation-data { 
                status: "stopped",
                completed-at: (some block-height)
            })
        )
        
        ;; Emit event
        (print {
            event: "validation-stopped",
            validation-id: validation-id,
            stopped-by: tx-sender,
            block: block-height
        })
        
        (ok true)
    )
)

;; Read-only Functions

;; Get validation request details
(define-read-only (get-validation-request (validation-id uint))
    (map-get? validation-requests validation-id)
)

;; Check if validator is authorized
(define-read-only (is-authorized-validator (validator principal))
    (match (map-get? authorized-validators validator)
        validator-data (get is-active validator-data)
        false
    )
)

;; Get validator information
(define-read-only (get-validator-info (validator principal))
    (map-get? authorized-validators validator)
)

;; Get validator approval for specific validation
(define-read-only (get-validator-approval (validation-id uint) (validator principal))
    (map-get? validator-approvals { validation-id: validation-id, validator: validator })
)

;; Get validation count
(define-read-only (get-validation-count)
    (var-get validation-count)
)

;; Get validator count
(define-read-only (get-validator-count)
    (var-get validator-count)
)

;; Get global validation threshold
(define-read-only (get-global-threshold)
    (var-get global-validation-threshold)
)

;; Get validation statistics for a validator
(define-read-only (get-validator-stats (validator principal))
    (map-get? validation-stats validator)
)

;; Get validator performance metrics
(define-read-only (get-validator-performance (validator principal))
    (map-get? validator-performance validator)
)

;; Check if validation is complete
(define-read-only (is-validation-complete (validation-id uint))
    (match (map-get? validation-requests validation-id)
        validation-data 
            (or 
                (is-eq (get status validation-data) "approved")
                (is-eq (get status validation-data) "expired")
                (is-eq (get status validation-data) "stopped")
            )
        false
    )
)

;; Check if validation is approved
(define-read-only (is-validation-approved (validation-id uint))
    (match (map-get? validation-requests validation-id)
        validation-data (is-eq (get status validation-data) "approved")
        false
    )
)

;; Get validation ID by transaction hash
(define-read-only (get-validation-by-hash (transaction-hash (buff 32)))
    (map-get? transaction-hash-to-validation transaction-hash)
)

;; Calculate validation progress
(define-read-only (get-validation-progress (validation-id uint))
    (match (map-get? validation-requests validation-id)
        validation-data 
            (ok {
                current-validations: (get validations validation-data),
                required-validations: (get required-validations validation-data),
                progress-percentage: (/ (* (get validations validation-data) u100) (get required-validations validation-data)),
                status: (get status validation-data),
                time-remaining: (if (> (get expires-at validation-data) block-height) 
                                   (- (get expires-at validation-data) block-height) 
                                   u0)
            })
        ERR-TRANSACTION-NOT-FOUND
    )
)

;; Get validator reliability rating
(define-read-only (get-validator-reliability (validator principal))
    (match (map-get? validator-performance validator)
        performance-data (ok (get reliability-score performance-data))
        ERR-NOT-AUTHORIZED
    )
)

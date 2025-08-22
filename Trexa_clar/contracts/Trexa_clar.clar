;; Trexa.clar
;; Trexa Contract for creating and claiming bounties using SIP-10 tokens
;; Version: 1.1.0

;; ========== Constants ==========

;; Error codes
(define-constant ERR-BOUNTY-EXISTS u200)
(define-constant ERR-NOT-ACTIVE u201) 
(define-constant ERR-INSUFFICIENT-FUNDS u202)
(define-constant ERR-NOT-FOUND u203)
(define-constant ERR-UNAUTHORIZED u204)
(define-constant ERR-EXPIRED u205)
(define-constant ERR-INVALID-REWARD u206)
(define-constant ERR-EMPTY-DESCRIPTION u207)
(define-constant ERR-MAX-DURATION-EXCEEDED u208)

;; Status constants
(define-constant STATUS-ACTIVE "active")
(define-constant STATUS-CLAIMED "claimed")
(define-constant STATUS-EXPIRED "expired")
(define-constant STATUS-WITHDRAWN "withdrawn")

;; Contract owner (for potential upgrades or admin functions)
(define-constant CONTRACT-OWNER tx-sender)

;; Maximum duration time (30 days in blocks, assuming ~10 min per block)
(define-constant MAX-DURATION-BLOCKS u4320) ;; ~30 days

;; ========== Traits ==========

;; Define SIP-10 trait for fungible tokens
(define-trait sip-10-trait
  (
    (transfer (uint principal principal (optional (buff 34))) (response bool uint))
    (get-name () (response (string-ascii 32) uint))
    (get-symbol () (response (string-ascii 32) uint))
    (get-decimals () (response uint uint))
    (get-balance (principal) (response uint uint))
    (get-total-supply () (response uint uint))
    (get-token-uri () (response (optional (string-utf8 256)) uint))
  )
)

;; ========== Data Maps ==========

;; Main map to store bounties
(define-map bounty-board 
    {bounty-id : uint }
    { 
    issuer: principal,
    hunter: principal,
    reward: uint,
    posted-at: uint,
    deadline: uint,
    description: (optional (string-ascii 256)),
    status: (string-ascii 16),
    claim-tx: (optional (buff 32)), ;; txid when claimed
    token-contract: principal ;; Store which token contract to use
    })

;; Index of bounties by issuer
(define-map bounties-by-issuer 
    { issuer: principal } 
    { bounty-ids: (list 50 uint)
})

;; Index of bounties by hunter
(define-map bounties-by-hunter 
    { hunter: principal } 
    { bounty-ids: (list 50 uint)
})

;; ========== Variables ==========

;; Counter for auto-incrementing IDs
(define-data-var next-bounty-id uint u0)

;; ========== Internal Functions ==========
(define-private (add-bounty-to-principal-list (user principal) (bounty-id uint))
  (let (
    (current-list-data (default-to {bounty-ids: (list)} (map-get? bounties-by-issuer {issuer: user})))
    (current-list (get bounty-ids current-list-data))
    (new-list (unwrap! (as-max-len? (append current-list bounty-id) u50) current-list))
  )
  (begin
    (map-set bounties-by-issuer {issuer: user} {bounty-ids: new-list})
    new-list)))

;; Check if current block height is past the deadline
(define-private (is-deadline-passed (deadline uint))
  (>= stacks-block-height deadline))

;; ========== Read-Only Functions ==========

;; Get the current bounty ID counter
(define-read-only (get-next-bounty-id)
  (ok (var-get next-bounty-id)))

;; Get details of a specific bounty
(define-read-only (get-bounty (bounty-id uint))
  (match (map-get? bounty-board {bounty-id: bounty-id})
    entry (ok entry)
    (err ERR-NOT-FOUND)))

;; Get IDs of all bounties issued by a principal
(define-read-only (get-issuer-bounties (issuer principal))
  (match (map-get? bounties-by-issuer {issuer: issuer})
    entry (ok (get bounty-ids entry))
    (ok (list))))

;; Get IDs of all bounties assigned to a hunter
(define-read-only (get-hunter-bounties (hunter principal))
  (match (map-get? bounties-by-hunter {hunter: hunter})
    entry (ok (get bounty-ids entry))
    (ok (list))))

;; Check if a bounty is expired but not marked as expired yet
(define-read-only (check-bounty-expired (bounty-id uint))
  (match (map-get? bounty-board {bounty-id: bounty-id})
    bounty (if (and 
                (is-eq (get status bounty) STATUS-ACTIVE) 
                (is-deadline-passed (get deadline bounty)))
             (ok true)
             (ok false))
    (err ERR-NOT-FOUND)))

;; ========== Public Functions ==========
;; Post a new bounty
(define-public (post-bounty 
  (reward uint) 
  (duration uint) 
  (description (optional (string-ascii 256)))
  (token-contract <sip-10-trait>)
  (hunter principal))
  (let ((new-bounty-id (+ (var-get next-bounty-id) u1))
        (deadline-height (+ stacks-block-height duration)))
    (begin
      ;; Validate inputs
      (asserts! (> reward u0) (err ERR-INVALID-REWARD))
      (asserts! (<= duration MAX-DURATION-BLOCKS) (err ERR-MAX-DURATION-EXCEEDED))
      
      ;; Set new ID and add to map
      (var-set next-bounty-id new-bounty-id)
      (map-set bounty-board 
        {bounty-id: new-bounty-id} 
        {
          issuer: tx-sender,
          hunter: hunter,
          reward: reward,
          posted-at: stacks-block-height,
          deadline: deadline-height,
          description: description,
          status: STATUS-ACTIVE,
          claim-tx: none,
          token-contract: (contract-of token-contract)
        })
      
      ;; Add to issuer's index
      (let ((issuer-result (add-bounty-to-principal-list tx-sender new-bounty-id)))
        ;; If hunter is different from issuer, add to hunter's index too
        (if (not (is-eq hunter tx-sender))
            (let ((hunter-result (add-bounty-to-principal-list hunter new-bounty-id)))
              true)
            true))
      
      ;; Emit event
      (print {event: "bounty-posted", bounty-id: new-bounty-id, issuer: tx-sender, reward: reward})
      (ok new-bounty-id))))

;; Claim a bounty (pay the hunter)
(define-public (claim-bounty (bounty-id uint) (token-contract <sip-10-trait>))
  (let ((bounty (unwrap! (map-get? bounty-board {bounty-id: bounty-id}) (err ERR-NOT-FOUND))))
    (begin
      ;; Verify the bounty is still active
      (asserts! (is-eq (get status bounty) STATUS-ACTIVE) (err ERR-NOT-ACTIVE))
      
      ;; Verify the bounty has not expired
      (asserts! (< stacks-block-height (get deadline bounty)) (err ERR-EXPIRED))
      
      ;; Verify token contract matches
      (asserts! (is-eq (contract-of token-contract) (get token-contract bounty)) (err ERR-UNAUTHORIZED))
      
      ;; Transfer tokens from sender to hunter
      (try! (contract-call? token-contract transfer 
               (get reward bounty) 
               tx-sender 
               (get hunter bounty) 
               none)) 
      
      ;; Update bounty status to claimed
      (map-set bounty-board {bounty-id: bounty-id} 
        (merge bounty {
          status: STATUS-CLAIMED,
          claim-tx: none
        }))
      
      ;; Emit claim event
      (print {
        event: "bounty-claimed", 
        bounty-id: bounty-id, 
        from: tx-sender, 
        to: (get hunter bounty), 
        reward: (get reward bounty),
        description: (get description bounty)
      })
      
      (ok bounty-id)
    )))

;; Withdraw a bounty (issuer only)
(define-public (withdraw-bounty (bounty-id uint))
  (let ((bounty (unwrap! (map-get? bounty-board {bounty-id: bounty-id}) (err ERR-NOT-FOUND))))
    (begin
      ;; Verify sender is the issuer
      (asserts! (is-eq tx-sender (get issuer bounty)) (err ERR-UNAUTHORIZED))
      
      ;; Verify the bounty is still active
      (asserts! (is-eq (get status bounty) STATUS-ACTIVE) (err ERR-NOT-ACTIVE))
      
      ;; Update bounty status to withdrawn
      (map-set bounty-board {bounty-id: bounty-id} (merge bounty {status: STATUS-WITHDRAWN}))
      
      ;; Emit event
      (print {event: "bounty-withdrawn", bounty-id: bounty-id, issuer: tx-sender})
      (ok bounty-id))))

;; Mark a bounty as expired (can be called by anyone, but only if actually expired)
(define-public (mark-bounty-expired (bounty-id uint))
  (let ((bounty (unwrap! (map-get? bounty-board {bounty-id: bounty-id}) (err ERR-NOT-FOUND))))
    (begin
      ;; Verify the bounty is still active
      (asserts! (is-eq (get status bounty) STATUS-ACTIVE) (err ERR-NOT-ACTIVE))
      
      ;; Verify the bounty has actually expired
      (asserts! (is-deadline-passed (get deadline bounty)) (err u207))
      
      ;; Update bounty status to expired
      (map-set bounty-board {bounty-id: bounty-id} (merge bounty {status: STATUS-EXPIRED}))
      
      ;; Emit event
      (print {event: "bounty-expired", bounty-id: bounty-id})
      (ok bounty-id))))

;; Batch function to get multiple bounties (useful for UIs)
(define-public (get-multiple-bounties (bounty-ids (list 20 uint)))
  (ok (map get-bounty-or-none bounty-ids)))

;; Helper for batch function
(define-private (get-bounty-or-none (bounty-id uint))
  (map-get? bounty-board {bounty-id: bounty-id}))
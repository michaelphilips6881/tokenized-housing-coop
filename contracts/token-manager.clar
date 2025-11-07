;; Token Manager Contract for Tokenized Housing Cooperatives
;; This contract manages cooperative membership tokens (CMT) representing ownership shares
;; in housing cooperatives. It handles token issuance, transfers, and member management.

;; Define the cooperative membership token (CMT)
(define-fungible-token cooperative-membership-token)

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-token-owner (err u101))
(define-constant err-insufficient-balance (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-member-exists (err u104))
(define-constant err-member-not-found (err u105))
(define-constant err-transfer-failed (err u106))
(define-constant err-unauthorized (err u107))
(define-constant err-invalid-recipient (err u108))

;; Data variables
(define-data-var total-supply uint u0)
(define-data-var token-name (string-ascii 32) "Cooperative Membership Token")
(define-data-var token-symbol (string-ascii 10) "CMT")
(define-data-var token-decimals uint u6)
(define-data-var cooperative-address principal contract-owner)

;; Data maps
(define-map members
  principal
  {
    joined-at: uint,
    total-tokens: uint,
    voting-power: uint,
    is-active: bool,
  }
)

(define-map token-balances
  principal
  uint
)
(define-map allowances
  {
    owner: principal,
    spender: principal,
  }
  uint
)
(define-map member-history
  principal
  {
    total-purchased: uint,
    total-sold: uint,
    last-transaction: uint,
  }
)

;; Read-only functions
(define-read-only (get-name)
  (ok (var-get token-name))
)

(define-read-only (get-symbol)
  (ok (var-get token-symbol))
)

(define-read-only (get-decimals)
  (ok (var-get token-decimals))
)

(define-read-only (get-total-supply)
  (ok (var-get total-supply))
)

(define-read-only (get-balance (user principal))
  (ok (ft-get-balance cooperative-membership-token user))
)

(define-read-only (get-member-info (member principal))
  (map-get? members member)
)

(define-read-only (get-member-history (member principal))
  (map-get? member-history member)
)

(define-read-only (is-member (user principal))
  (match (map-get? members user)
    member-data (get is-active member-data)
    false
  )
)

(define-read-only (get-voting-power (member principal))
  (match (map-get? members member)
    member-data (if (get is-active member-data)
      (get voting-power member-data)
      u0
    )
    u0
  )
)

(define-read-only (calculate-voting-power (token-amount uint))
  (if (> token-amount u0)
    (+ u1 (/ token-amount u1000)) ;; Base 1 vote + 1 per 1000 tokens
    u0
  )
)

;; Private functions
(define-private (update-member-data
    (member principal)
    (token-change int)
    (is-purchase bool)
  )
  (let (
      (current-member (default-to {
        joined-at: block-height,
        total-tokens: u0,
        voting-power: u0,
        is-active: true,
      }
        (map-get? members member)
      ))
      (new-token-amount (if (>= token-change 0)
        (+ (get total-tokens current-member) (to-uint token-change))
        (if (>= (get total-tokens current-member) (to-uint (- 0 token-change)))
          (- (get total-tokens current-member) (to-uint (- 0 token-change)))
          u0
        )
      ))
      (new-voting-power (calculate-voting-power new-token-amount))
      (current-history (default-to {
        total-purchased: u0,
        total-sold: u0,
        last-transaction: block-height,
      }
        (map-get? member-history member)
      ))
    )
    ;; Update member data
    (map-set members member {
      joined-at: (get joined-at current-member),
      total-tokens: new-token-amount,
      voting-power: new-voting-power,
      is-active: (> new-token-amount u0),
    })

    ;; Update member history
    (map-set member-history member {
      total-purchased: (if is-purchase
        (+ (get total-purchased current-history) (to-uint token-change))
        (get total-purchased current-history)
      ),
      total-sold: (if (not is-purchase)
        (+ (get total-sold current-history) (to-uint (- 0 token-change)))
        (get total-sold current-history)
      ),
      last-transaction: block-height,
    })

    (ok new-token-amount)
  )
)

;; Public functions
(define-public (set-cooperative-address (new-address principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set cooperative-address new-address)
    (ok true)
  )
)

(define-public (mint-tokens
    (recipient principal)
    (amount uint)
  )
  (begin
    (asserts!
      (or
        (is-eq tx-sender contract-owner)
        (is-eq tx-sender (var-get cooperative-address))
      )
      err-unauthorized
    )
    (asserts! (> amount u0) err-invalid-amount)

    ;; Mint tokens
    (try! (ft-mint? cooperative-membership-token amount recipient))

    ;; Update total supply
    (var-set total-supply (+ (var-get total-supply) amount))

    ;; Update member data
    (unwrap! (update-member-data recipient (to-int amount) true) err-unauthorized)

    (ok amount)
  )
)

(define-public (burn-tokens (amount uint))
  (let ((current-balance (ft-get-balance cooperative-membership-token tx-sender)))
    (asserts! (>= current-balance amount) err-insufficient-balance)
    (asserts! (> amount u0) err-invalid-amount)

    ;; Burn tokens
    (try! (ft-burn? cooperative-membership-token amount tx-sender))

    ;; Update total supply
    (var-set total-supply (- (var-get total-supply) amount))

    ;; Update member data
    (unwrap! (update-member-data tx-sender (- 0 (to-int amount)) false)
      err-unauthorized
    )

    (ok amount)
  )
)

(define-public (transfer
    (amount uint)
    (sender principal)
    (recipient principal)
    (memo (optional (buff 34)))
  )
  (begin
    (asserts!
      (or
        (is-eq tx-sender sender)
        (is-eq tx-sender contract-owner)
        (is-eq tx-sender (var-get cooperative-address))
      )
      err-unauthorized
    )
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (not (is-eq sender recipient)) err-invalid-recipient)

    ;; Transfer tokens
    (try! (ft-transfer? cooperative-membership-token amount sender recipient))

    ;; Update sender member data
    (unwrap! (update-member-data sender (- 0 (to-int amount)) false)
      err-unauthorized
    )

    ;; Update recipient member data
    (unwrap! (update-member-data recipient (to-int amount) true) err-unauthorized)

    (print {
      action: "transfer",
      amount: amount,
      sender: sender,
      recipient: recipient,
      memo: memo,
    })
    (ok true)
  )
)

(define-public (join-cooperative (initial-tokens uint))
  (begin
    (asserts! (> initial-tokens u0) err-invalid-amount)
    (asserts! (not (is-member tx-sender)) err-member-exists)

    ;; This would typically require payment, but for demo we'll just mint
    (try! (mint-tokens tx-sender initial-tokens))

    (print {
      action: "join-cooperative",
      member: tx-sender,
      initial-tokens: initial-tokens,
    })
    (ok true)
  )
)

(define-public (leave-cooperative)
  (let ((current-balance (ft-get-balance cooperative-membership-token tx-sender)))
    (asserts! (is-member tx-sender) err-member-not-found)

    ;; Burn all tokens
    (if (> current-balance u0)
      (begin
        (try! (burn-tokens current-balance))
        current-balance
      )
      u0
    )

    ;; Deactivate member
    (map-set members tx-sender {
      joined-at: (default-to block-height (get joined-at (map-get? members tx-sender))),
      total-tokens: u0,
      voting-power: u0,
      is-active: false,
    })

    (print {
      action: "leave-cooperative",
      member: tx-sender,
      tokens-burned: current-balance,
    })
    (ok true)
  )
)

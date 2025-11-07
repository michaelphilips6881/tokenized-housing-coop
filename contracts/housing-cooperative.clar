;; Housing Cooperative Contract for Tokenized Property Management
;; This contract manages the core cooperative functionality including property management,
;; governance, voting, expense tracking, and dividend distribution.

;; Import token manager functions (simulated)
;; In reality, we'd import or call the token-manager contract

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-member (err u201))
(define-constant err-insufficient-voting-power (err u202))
(define-constant err-proposal-not-found (err u203))
(define-constant err-proposal-expired (err u204))
(define-constant err-proposal-not-active (err u205))
(define-constant err-already-voted (err u206))
(define-constant err-invalid-amount (err u207))
(define-constant err-property-not-found (err u208))
(define-constant err-insufficient-funds (err u209))
(define-constant err-invalid-proposal (err u210))
(define-constant err-unauthorized (err u211))

;; Data variables
(define-data-var cooperative-name (string-ascii 50) "Housing Cooperative")
(define-data-var total-properties uint u0)
(define-data-var total-proposals uint u0)
(define-data-var cooperative-treasury uint u0)
(define-data-var minimum-voting-power uint u1)
(define-data-var proposal-duration uint u1440) ;; ~10 days in blocks
(define-data-var token-manager-contract principal contract-owner)

;; Property data structure
(define-map properties
  uint
  {
    address: (string-ascii 100),
    property-type: (string-ascii 20),
    purchase-price: uint,
    current-value: uint,
    monthly-rent: uint,
    expenses: uint,
    is-rented: bool,
    created-at: uint,
  }
)

;; Proposal data structure
(define-map proposals
  uint
  {
    proposer: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    proposal-type: (string-ascii 20), ;; "expense", "property", "governance"
    amount: uint,
    target: (optional principal),
    votes-for: uint,
    votes-against: uint,
    created-at: uint,
    expires-at: uint,
    executed: bool,
    is-active: bool,
  }
)

;; Voting records
(define-map votes
  {
    proposal-id: uint,
    voter: principal,
  }
  {
    vote: bool, ;; true for yes, false for no
    voting-power: uint,
    voted-at: uint,
  }
)

;; Member dividend tracking
(define-map dividend-records
  principal
  {
    total-earned: uint,
    last-claim: uint,
    pending-amount: uint,
  }
)

;; Expense tracking
(define-map expenses
  uint
  {
    property-id: uint,
    amount: uint,
    description: (string-ascii 200),
    expense-type: (string-ascii 30),
    paid-by: principal,
    created-at: uint,
    approved: bool,
  }
)

(define-data-var next-expense-id uint u1)

;; Read-only functions
(define-read-only (get-cooperative-info)
  (ok {
    name: (var-get cooperative-name),
    total-properties: (var-get total-properties),
    total-proposals: (var-get total-proposals),
    treasury: (var-get cooperative-treasury),
    minimum-voting-power: (var-get minimum-voting-power),
  })
)

(define-read-only (get-property (property-id uint))
  (map-get? properties property-id)
)

(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals proposal-id)
)

(define-read-only (get-vote
    (proposal-id uint)
    (voter principal)
  )
  (map-get? votes {
    proposal-id: proposal-id,
    voter: voter,
  })
)

(define-read-only (get-dividend-record (member principal))
  (map-get? dividend-records member)
)

(define-read-only (get-expense (expense-id uint))
  (map-get? expenses expense-id)
)

(define-read-only (calculate-dividend-share
    (member principal)
    (total-income uint)
  )
  ;; Simplified calculation - in reality would call token-manager contract
  (let (
      (member-tokens u1000) ;; Would get from token-manager
      (total-tokens u10000) ;; Would get total supply from token-manager
    )
    (if (> total-tokens u0)
      (/ (* total-income member-tokens) total-tokens)
      u0
    )
  )
)

(define-read-only (is-proposal-passed (proposal-id uint))
  (match (map-get? proposals proposal-id)
    proposal (let (
        (total-votes (+ (get votes-for proposal) (get votes-against proposal)))
        (votes-for (get votes-for proposal))
      )
      (and
        (> total-votes u0)
        (> votes-for (get votes-against proposal))
        (>= votes-for (/ total-votes u2)) ;; Simple majority
      )
    )
    false
  )
)

;; Private functions
(define-private (distribute-rental-income
    (property-id uint)
    (income uint)
  )
  ;; Simplified dividend distribution
  ;; In practice, this would iterate through all members
  (begin
    (var-set cooperative-treasury (+ (var-get cooperative-treasury) income))
    (ok true)
  )
)

(define-private (validate-member (member principal))
  ;; Simplified validation - in reality would call token-manager contract
  true
  ;; Assume all are valid members for demo
)

;; Public functions
(define-public (set-cooperative-name (new-name (string-ascii 50)))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set cooperative-name new-name)
    (ok true)
  )
)

(define-public (add-property
    (address (string-ascii 100))
    (property-type (string-ascii 20))
    (purchase-price uint)
    (monthly-rent uint)
  )
  (let ((property-id (+ (var-get total-properties) u1)))
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> purchase-price u0) err-invalid-amount)

    (map-set properties property-id {
      address: address,
      property-type: property-type,
      purchase-price: purchase-price,
      current-value: purchase-price,
      monthly-rent: monthly-rent,
      expenses: u0,
      is-rented: false,
      created-at: block-height,
    })

    (var-set total-properties property-id)
    (print {
      action: "property-added",
      property-id: property-id,
      address: address,
    })
    (ok property-id)
  )
)

(define-public (create-proposal
    (title (string-ascii 100))
    (description (string-ascii 500))
    (proposal-type (string-ascii 20))
    (amount uint)
    (target (optional principal))
  )
  (let (
      (proposal-id (+ (var-get total-proposals) u1))
      (expires-at (+ block-height (var-get proposal-duration)))
    )
    (asserts! (validate-member tx-sender) err-not-member)
    (asserts! (> (len title) u0) err-invalid-proposal)

    (map-set proposals proposal-id {
      proposer: tx-sender,
      title: title,
      description: description,
      proposal-type: proposal-type,
      amount: amount,
      target: target,
      votes-for: u0,
      votes-against: u0,
      created-at: block-height,
      expires-at: expires-at,
      executed: false,
      is-active: true,
    })

    (var-set total-proposals proposal-id)
    (print {
      action: "proposal-created",
      proposal-id: proposal-id,
      proposer: tx-sender,
      title: title,
    })
    (ok proposal-id)
  )
)

(define-public (vote-on-proposal
    (proposal-id uint)
    (vote-yes bool)
  )
  (let (
      (voter-power u10) ;; Simplified - would get from token-manager
      (existing-vote (map-get? votes {
        proposal-id: proposal-id,
        voter: tx-sender,
      }))
    )
    (asserts! (validate-member tx-sender) err-not-member)
    (asserts! (is-none existing-vote) err-already-voted)
    (asserts! (>= voter-power (var-get minimum-voting-power))
      err-insufficient-voting-power
    )

    (match (map-get? proposals proposal-id)
      proposal (begin
        (asserts! (get is-active proposal) err-proposal-not-active)
        (asserts! (<= block-height (get expires-at proposal))
          err-proposal-expired
        )

        ;; Record the vote
        (map-set votes {
          proposal-id: proposal-id,
          voter: tx-sender,
        } {
          vote: vote-yes,
          voting-power: voter-power,
          voted-at: block-height,
        })

        ;; Update proposal vote counts
        (map-set proposals proposal-id
          (merge proposal {
            votes-for: (if vote-yes
              (+ (get votes-for proposal) voter-power)
              (get votes-for proposal)
            ),
            votes-against: (if (not vote-yes)
              (+ (get votes-against proposal) voter-power)
              (get votes-against proposal)
            ),
          })
        )

        (print {
          action: "vote-cast",
          proposal-id: proposal-id,
          voter: tx-sender,
          vote: vote-yes,
          power: voter-power,
        })
        (ok true)
      )
      err-proposal-not-found
    )
  )
)

(define-public (execute-proposal (proposal-id uint))
  (match (map-get? proposals proposal-id)
    proposal (begin
      (asserts! (is-proposal-passed proposal-id) err-insufficient-voting-power)
      (asserts! (not (get executed proposal)) err-proposal-not-active)
      (asserts! (> block-height (get expires-at proposal))
        err-proposal-not-active
      )

      ;; Mark as executed
      (map-set proposals proposal-id
        (merge proposal {
          executed: true,
          is-active: false,
        })
      )

      ;; Execute based on proposal type
      (if (is-eq (get proposal-type proposal) "expense")
        (begin
          (asserts! (<= (get amount proposal) (var-get cooperative-treasury))
            err-insufficient-funds
          )
          (var-set cooperative-treasury
            (- (var-get cooperative-treasury) (get amount proposal))
          )
          (ok true)
        )
        (ok true)
      )
    )
    err-proposal-not-found
  )
)

(define-public (record-rental-income
    (property-id uint)
    (amount uint)
  )
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-some (map-get? properties property-id)) err-property-not-found)
    (asserts! (> amount u0) err-invalid-amount)

    ;; Add to treasury
    (var-set cooperative-treasury (+ (var-get cooperative-treasury) amount))

    ;; Distribute dividends (simplified)
    (unwrap! (distribute-rental-income property-id amount) err-unauthorized)

    (print {
      action: "rental-income-recorded",
      property-id: property-id,
      amount: amount,
    })
    (ok true)
  )
)

(define-public (record-expense
    (property-id uint)
    (amount uint)
    (description (string-ascii 200))
    (expense-type (string-ascii 30))
  )
  (let ((expense-id (var-get next-expense-id)))
    (asserts! (validate-member tx-sender) err-not-member)
    (asserts! (> amount u0) err-invalid-amount)

    (map-set expenses expense-id {
      property-id: property-id,
      amount: amount,
      description: description,
      expense-type: expense-type,
      paid-by: tx-sender,
      created-at: block-height,
      approved: false,
    })

    (var-set next-expense-id (+ expense-id u1))
    (print {
      action: "expense-recorded",
      expense-id: expense-id,
      amount: amount,
      description: description,
    })
    (ok expense-id)
  )
)

(define-public (approve-expense (expense-id uint))
  (match (map-get? expenses expense-id)
    expense (begin
      (asserts! (is-eq tx-sender contract-owner) err-owner-only)
      (asserts! (not (get approved expense)) err-invalid-proposal)

      ;; Mark as approved and deduct from treasury
      (map-set expenses expense-id (merge expense { approved: true }))

      (if (<= (get amount expense) (var-get cooperative-treasury))
        (begin
          (var-set cooperative-treasury
            (- (var-get cooperative-treasury) (get amount expense))
          )
          true
        )
        true ;; Note the expense even if treasury insufficient
      )

      (print {
        action: "expense-approved",
        expense-id: expense-id,
        amount: (get amount expense),
      })
      (ok true)
    )
    err-property-not-found
  )
)

(define-public (claim-dividend)
  (let (
      (member-dividend u100) ;; Simplified calculation
      (current-record (default-to {
        total-earned: u0,
        last-claim: u0,
        pending-amount: u0,
      }
        (map-get? dividend-records tx-sender)
      ))
    )
    (asserts! (validate-member tx-sender) err-not-member)
    (asserts! (> member-dividend u0) err-invalid-amount)
    (asserts! (<= member-dividend (var-get cooperative-treasury))
      err-insufficient-funds
    )

    ;; Update dividend record
    (map-set dividend-records tx-sender {
      total-earned: (+ (get total-earned current-record) member-dividend),
      last-claim: block-height,
      pending-amount: u0,
    })

    ;; Deduct from treasury
    (var-set cooperative-treasury
      (- (var-get cooperative-treasury) member-dividend)
    )

    (print {
      action: "dividend-claimed",
      member: tx-sender,
      amount: member-dividend,
    })
    (ok member-dividend)
  )
)

;; title: housing-cooperative
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

;; Maintenance Tracker Contract for Tokenized Housing Cooperatives
;; This contract manages maintenance requests, scheduling, and completion tracking
;; for cooperative properties. It operates independently without cross-contract calls.

;; Constants - Error codes using Clarity v3 format
(define-constant ERR_UNAUTHORIZED (err u300))
(define-constant ERR_NOT_FOUND (err u301))
(define-constant ERR_INVALID_STATUS (err u302))
(define-constant ERR_INVALID_PRIORITY (err u303))
(define-constant ERR_ALREADY_COMPLETED (err u304))
(define-constant ERR_INVALID_AMOUNT (err u305))
(define-constant ERR_INVALID_INPUT (err u306))
(define-constant ERR_SCHEDULE_CONFLICT (err u307))

;; Contract owner
(define-constant CONTRACT_OWNER tx-sender)

;; Priority levels
(define-constant PRIORITY_LOW u1)
(define-constant PRIORITY_MEDIUM u2)
(define-constant PRIORITY_HIGH u3)
(define-constant PRIORITY_URGENT u4)

;; Status types
(define-constant STATUS_PENDING u1)
(define-constant STATUS_SCHEDULED u2)
(define-constant STATUS_IN_PROGRESS u3)
(define-constant STATUS_COMPLETED u4)
(define-constant STATUS_CANCELLED u5)

;; Data variables
(define-data-var next-request-id uint u1)
(define-data-var total-requests uint u0)
(define-data-var total-completed uint u0)
(define-data-var total-cost uint u0)

;; Maintenance request structure
(define-map maintenance-requests
  uint
  {
    property-id: uint,
    requester: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    category: (string-ascii 50),
    priority: uint,
    status: uint,
    estimated-cost: uint,
    actual-cost: uint,
    contractor: (optional principal),
    requested-at: uint,
    scheduled-at: (optional uint),
    started-at: (optional uint),
    completed-at: (optional uint),
    is-emergency: bool,
  }
)

;; Maintenance schedules
(define-map maintenance-schedules
  uint
  {
    request-id: uint,
    contractor: principal,
    scheduled-date: uint,
    duration-hours: uint,
    notes: (string-ascii 300),
    created-by: principal,
    created-at: uint,
  }
)

;; Contractor information
(define-map contractors
  principal
  {
    name: (string-ascii 100),
    specialties: (string-ascii 200),
    contact-info: (string-ascii 150),
    total-jobs: uint,
    average-rating: uint,
    is-verified: bool,
    registered-at: uint,
  }
)

;; Property maintenance history
(define-map property-maintenance-stats
  uint
  {
    total-requests: uint,
    completed-requests: uint,
    total-cost: uint,
    last-maintenance: uint,
    avg-completion-time: uint,
  }
)

(define-data-var next-schedule-id uint u1)

;; Read-only functions
(define-read-only (get-maintenance-request (request-id uint))
  (map-get? maintenance-requests request-id)
)

(define-read-only (get-maintenance-schedule (schedule-id uint))
  (map-get? maintenance-schedules schedule-id)
)

(define-read-only (get-contractor-info (contractor principal))
  (map-get? contractors contractor)
)

(define-read-only (get-property-stats (property-id uint))
  (map-get? property-maintenance-stats property-id)
)

(define-read-only (get-contract-stats)
  (ok {
    total-requests: (var-get total-requests),
    total-completed: (var-get total-completed),
    total-cost: (var-get total-cost),
    next-request-id: (var-get next-request-id),
  })
)

(define-read-only (is-valid-priority (priority uint))
  (and (>= priority PRIORITY_LOW) (<= priority PRIORITY_URGENT))
)

(define-read-only (is-valid-status (status uint))
  (and (>= status STATUS_PENDING) (<= status STATUS_CANCELLED))
)

(define-read-only (calculate-completion-rate (property-id uint))
  (match (map-get? property-maintenance-stats property-id)
    stats (let (
        (total (get total-requests stats))
        (completed (get completed-requests stats))
      )
      (if (> total u0)
        (ok (/ (* completed u100) total))
        (ok u0)
      )
    )
    (ok u0)
  )
)

;; Private functions
(define-private (update-property-stats
    (property-id uint)
    (cost uint)
    (is-completion bool)
  )
  (let ((current-stats (default-to {
      total-requests: u0,
      completed-requests: u0,
      total-cost: u0,
      last-maintenance: u0,
      avg-completion-time: u0,
    }
      (map-get? property-maintenance-stats property-id)
    )))
    (map-set property-maintenance-stats property-id {
      total-requests: (+ (get total-requests current-stats) u1),
      completed-requests: (if is-completion
        (+ (get completed-requests current-stats) u1)
        (get completed-requests current-stats)
      ),
      total-cost: (+ (get total-cost current-stats) cost),
      last-maintenance: (if is-completion
        block-height
        (get last-maintenance current-stats)
      ),
      avg-completion-time: (get avg-completion-time current-stats),
    })
    (ok true)
  )
)

;; Public functions

;; Submit a new maintenance request
(define-public (submit-maintenance-request
    (property-id uint)
    (title (string-ascii 100))
    (description (string-ascii 500))
    (category (string-ascii 50))
    (priority uint)
    (estimated-cost uint)
    (is-emergency bool)
  )
  (let ((request-id (var-get next-request-id)))
    (asserts! (> (len title) u0) ERR_INVALID_INPUT)
    (asserts! (> (len description) u0) ERR_INVALID_INPUT)
    (asserts! (is-valid-priority priority) ERR_INVALID_PRIORITY)

    (map-set maintenance-requests request-id {
      property-id: property-id,
      requester: tx-sender,
      title: title,
      description: description,
      category: category,
      priority: priority,
      status: STATUS_PENDING,
      estimated-cost: estimated-cost,
      actual-cost: u0,
      contractor: none,
      requested-at: block-height,
      scheduled-at: none,
      started-at: none,
      completed-at: none,
      is-emergency: is-emergency,
    })

    (var-set next-request-id (+ request-id u1))
    (var-set total-requests (+ (var-get total-requests) u1))

    (unwrap-panic (update-property-stats property-id u0 false))

    (print {
      action: "maintenance-request-submitted",
      request-id: request-id,
      property-id: property-id,
      title: title,
      is-emergency: is-emergency,
    })
    (ok request-id)
  )
)

;; Update maintenance request status
(define-public (update-request-status
    (request-id uint)
    (new-status uint)
  )
  (match (map-get? maintenance-requests request-id)
    request (begin
      (asserts!
        (or
          (is-eq tx-sender (get requester request))
          (is-eq tx-sender CONTRACT_OWNER)
          (is-some (get contractor request))
        )
        ERR_UNAUTHORIZED
      )
      (asserts! (is-valid-status new-status) ERR_INVALID_STATUS)
      (asserts! (not (is-eq (get status request) STATUS_COMPLETED))
        ERR_ALREADY_COMPLETED
      )

      (map-set maintenance-requests request-id
        (merge request {
          status: new-status,
          started-at: (if (is-eq new-status STATUS_IN_PROGRESS)
            (some block-height)
            (get started-at request)
          ),
        })
      )

      (print {
        action: "status-updated",
        request-id: request-id,
        new-status: new-status,
      })
      (ok true)
    )
    ERR_NOT_FOUND
  )
)

;; Assign contractor to maintenance request
(define-public (assign-contractor
    (request-id uint)
    (contractor principal)
  )
  (match (map-get? maintenance-requests request-id)
    request (begin
      (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
      (asserts! (is-eq (get status request) STATUS_PENDING) ERR_INVALID_STATUS)

      (map-set maintenance-requests request-id
        (merge request {
          contractor: (some contractor),
          status: STATUS_SCHEDULED,
        })
      )

      ;; Update contractor stats if they exist
      (match (map-get? contractors contractor)
        contractor-info
        (map-set contractors contractor
          (merge contractor-info { total-jobs: (+ (get total-jobs contractor-info) u1) })
        )
        true ;; Contractor not registered yet, that's okay
      )

      (print {
        action: "contractor-assigned",
        request-id: request-id,
        contractor: contractor,
      })
      (ok true)
    )
    ERR_NOT_FOUND
  )
)

;; Complete maintenance request
(define-public (complete-maintenance
    (request-id uint)
    (actual-cost uint)
  )
  (match (map-get? maintenance-requests request-id)
    request (begin
      (asserts!
        (or
          (is-eq tx-sender CONTRACT_OWNER)
          (is-some (get contractor request))
        )
        ERR_UNAUTHORIZED
      )
      (asserts! (not (is-eq (get status request) STATUS_COMPLETED))
        ERR_ALREADY_COMPLETED
      )
      (asserts! (> actual-cost u0) ERR_INVALID_AMOUNT)

      (map-set maintenance-requests request-id
        (merge request {
          status: STATUS_COMPLETED,
          actual-cost: actual-cost,
          completed-at: (some block-height),
        })
      )

      ;; Update global stats
      (var-set total-completed (+ (var-get total-completed) u1))
      (var-set total-cost (+ (var-get total-cost) actual-cost))

      ;; Update property stats
      (unwrap-panic (update-property-stats (get property-id request) actual-cost true))

      (print {
        action: "maintenance-completed",
        request-id: request-id,
        actual-cost: actual-cost,
        completion-time: block-height,
      })
      (ok true)
    )
    ERR_NOT_FOUND
  )
)

;; Register a contractor
(define-public (register-contractor
    (name (string-ascii 100))
    (specialties (string-ascii 200))
    (contact-info (string-ascii 150))
  )
  (begin
    (asserts! (> (len name) u0) ERR_INVALID_INPUT)
    (asserts! (> (len specialties) u0) ERR_INVALID_INPUT)

    (map-set contractors tx-sender {
      name: name,
      specialties: specialties,
      contact-info: contact-info,
      total-jobs: u0,
      average-rating: u0,
      is-verified: false,
      registered-at: block-height,
    })

    (print {
      action: "contractor-registered",
      contractor: tx-sender,
      name: name,
    })
    (ok true)
  )
)

;; Verify contractor (owner only)
(define-public (verify-contractor (contractor principal))
  (match (map-get? contractors contractor)
    contractor-info (begin
      (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)

      (map-set contractors contractor
        (merge contractor-info { is-verified: true })
      )

      (print {
        action: "contractor-verified",
        contractor: contractor,
      })
      (ok true)
    )
    ERR_NOT_FOUND
  )
)

;; Create maintenance schedule
(define-public (create-maintenance-schedule
    (request-id uint)
    (contractor principal)
    (scheduled-date uint)
    (duration-hours uint)
    (notes (string-ascii 300))
  )
  (let ((schedule-id (var-get next-schedule-id)))
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (> scheduled-date block-height) ERR_INVALID_INPUT)
    (asserts! (> duration-hours u0) ERR_INVALID_INPUT)
    (asserts! (is-some (map-get? maintenance-requests request-id)) ERR_NOT_FOUND)

    (map-set maintenance-schedules schedule-id {
      request-id: request-id,
      contractor: contractor,
      scheduled-date: scheduled-date,
      duration-hours: duration-hours,
      notes: notes,
      created-by: tx-sender,
      created-at: block-height,
    })

    ;; Update request with scheduled date
    (match (map-get? maintenance-requests request-id)
      request (map-set maintenance-requests request-id
        (merge request { scheduled-at: (some scheduled-date) })
      )
      false
    )

    (var-set next-schedule-id (+ schedule-id u1))

    (print {
      action: "maintenance-scheduled",
      schedule-id: schedule-id,
      request-id: request-id,
      scheduled-date: scheduled-date,
    })
    (ok schedule-id)
  )
)

;; Get requests by status
(define-read-only (get-requests-by-status-count (status uint))
  (ok (if (is-valid-status status)
    u0
    u0
  ))
  ;; Simplified for demo
)

;; Emergency maintenance functions
(define-public (escalate-to-emergency (request-id uint))
  (match (map-get? maintenance-requests request-id)
    request (begin
      (asserts!
        (or
          (is-eq tx-sender (get requester request))
          (is-eq tx-sender CONTRACT_OWNER)
        )
        ERR_UNAUTHORIZED
      )
      (asserts! (not (get is-emergency request)) ERR_INVALID_STATUS)

      (map-set maintenance-requests request-id
        (merge request {
          is-emergency: true,
          priority: PRIORITY_URGENT,
        })
      )

      (print {
        action: "escalated-to-emergency",
        request-id: request-id,
      })
      (ok true)
    )
    ERR_NOT_FOUND
  )
)

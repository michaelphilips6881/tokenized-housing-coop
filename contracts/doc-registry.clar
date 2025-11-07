(define-constant contract-owner tx-sender)
(define-constant err-already-exists (err u100))
(define-constant err-not-owner (err u101))
(define-constant err-not-found (err u102))

(define-map documents
  (buff 32)
  {
    owner: principal,
    title: (string-utf8 128),
    timestamp: uint,
    revoked: bool,
  }
)

(define-map owner-document-list
  {
    owner: principal,
    index: uint,
  }
  (buff 32)
)
(define-map owner-document-count
  principal
  uint
)

(define-read-only (get-document (hash (buff 32)))
  (map-get? documents hash)
)

(define-read-only (get-owner-document-count (owner principal))
  (default-to u0 (map-get? owner-document-count owner))
)

(define-read-only (get-owner-document-at
    (owner principal)
    (idx uint)
  )
  (map-get? owner-document-list {
    owner: owner,
    index: idx,
  })
)

(define-read-only (is-document-revoked (hash (buff 32)))
  (match (map-get? documents hash)
    doc (get revoked doc)
    false
  )
)

(define-public (register-document
    (hash (buff 32))
    (title (string-utf8 128))
  )
  (let (
      (existing-doc (map-get? documents hash))
      (sender tx-sender)
      (current-count (default-to u0 (map-get? owner-document-count sender)))
    )
    (if (is-some existing-doc)
      err-already-exists
      (begin
        (map-set documents hash {
          owner: sender,
          title: title,
          timestamp: block-height,
          revoked: false,
        })
        (map-set owner-document-list {
          owner: sender,
          index: current-count,
        }
          hash
        )
        (map-set owner-document-count sender (+ current-count u1))
        (ok true)
      )
    )
  )
)

(define-public (revoke-document (hash (buff 32)))
  (match (map-get? documents hash)
    doc (if (is-eq tx-sender (get owner doc))
      (begin
        (map-set documents hash (merge doc { revoked: true }))
        (ok true)
      )
      err-not-owner
    )
    err-not-found
  )
)

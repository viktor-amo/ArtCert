;; ArtCert - NFT Certificates of Authenticity and Provenance for Physical Artwork
;; Issues on-chain certificates anchoring creative ownership and detailed provenance records.

;; ============================================================
;; Constants
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)

(define-constant ERR-NOT-OWNER             (err u100))
(define-constant ERR-NOT-AUTHORIZED        (err u101))
(define-constant ERR-CERT-NOT-FOUND        (err u102))
(define-constant ERR-ALREADY-EXISTS        (err u103))
(define-constant ERR-INVALID-PARAM         (err u104))
(define-constant ERR-TRANSFER-BLOCKED      (err u105))
(define-constant ERR-PROVENANCE-NOT-FOUND  (err u106))
(define-constant ERR-CERT-REVOKED          (err u107))
(define-constant ERR-APPRAISER-NOT-FOUND   (err u108))
(define-constant ERR-NOT-APPRAISER         (err u109))
(define-constant ERR-ALREADY-REGISTERED    (err u110))

;; ============================================================
;; SIP-009 NFT token definition
;; ============================================================

(define-non-fungible-token art-cert uint)

;; ============================================================
;; Data variables
;; ============================================================

;; Auto-incrementing certificate ID counter
(define-data-var last-cert-id uint u0)

;; Auto-incrementing provenance entry ID counter
(define-data-var last-provenance-id uint u0)

;; ============================================================
;; Certificate core data
;; ============================================================

;; Primary certificate metadata
(define-map certificates
  { cert-id: uint }
  {
    owner:        principal,
    artist:       (string-ascii 64),
    title:        (string-ascii 128),
    medium:       (string-ascii 64),
    dimensions:   (string-ascii 64),
    year-created: uint,
    edition:      (string-ascii 32),   ;; e.g. "1/1", "3/10", "unique"
    artwork-hash: (buff 32),           ;; SHA-256 of hi-res artwork image
    metadata-uri: (string-ascii 256),  ;; IPFS / Arweave URI for extended metadata
    issued-by:    principal,           ;; issuer (contract owner or approved appraiser)
    issued-at:    uint,                ;; stacks-block-height at issuance
    revoked:      bool,
    transferable: bool                 ;; owner can lock transfer
  }
)

;; Appraisal records attached to a certificate
(define-map appraisals
  { cert-id: uint, appraisal-id: uint }
  {
    appraiser:      principal,
    appraiser-name: (string-ascii 64),
    valuation-usd:  uint,              ;; USD cents (e.g. 150000 = $1,500.00)
    appraised-at:   uint,
    notes:          (string-ascii 256)
  }
)

;; Count of appraisals per cert
(define-map appraisal-count { cert-id: uint } uint)

;; Provenance history entries (ownership, exhibition, loan, restoration)
(define-map provenance-entries
  { provenance-id: uint }
  {
    cert-id:     uint,
    entry-type:  (string-ascii 16),    ;; "ownership", "exhibition", "loan", "restoration"
    from-party:  (string-ascii 64),
    to-party:    (string-ascii 64),
    location:    (string-ascii 128),
    recorded-at: uint,                 ;; stacks-block-height
    recorded-by: principal,
    notes:       (string-ascii 256)
  }
)

;; Sequential index of provenance IDs per certificate
(define-map cert-provenance-index
  { cert-id: uint, seq: uint }
  { provenance-id: uint }
)

(define-map cert-provenance-count { cert-id: uint } uint)

;; Registered appraisers approved by contract owner
(define-map appraisers
  { appraiser: principal }
  {
    name:          (string-ascii 64),
    registered-at: uint,
    active:        bool
  }
)

;; Token URI map (SIP-009 compatible)
(define-map token-uri { cert-id: uint } (string-ascii 256))

;; ============================================================
;; Private helpers
;; ============================================================

(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (is-approved-appraiser (who principal))
  (match (map-get? appraisers { appraiser: who })
    entry (get active entry)
    false
  )
)

(define-private (increment-cert-id)
  (let ((next-id (+ (var-get last-cert-id) u1)))
    (var-set last-cert-id next-id)
    next-id
  )
)

(define-private (increment-provenance-id)
  (let ((next-id (+ (var-get last-provenance-id) u1)))
    (var-set last-provenance-id next-id)
    next-id
  )
)

(define-private (record-provenance
    (cert-id    uint)
    (entry-type (string-ascii 16))
    (from-party (string-ascii 64))
    (to-party   (string-ascii 64))
    (location   (string-ascii 128))
    (notes      (string-ascii 256))
    (recorder   principal)
  )
  (let (
    (prov-id  (increment-provenance-id))
    (prov-seq (default-to u0 (map-get? cert-provenance-count { cert-id: cert-id })))
  )
    (map-set provenance-entries
      { provenance-id: prov-id }
      {
        cert-id:     cert-id,
        entry-type:  entry-type,
        from-party:  from-party,
        to-party:    to-party,
        location:    location,
        recorded-at: stacks-block-height,
        recorded-by: recorder,
        notes:       notes
      }
    )
    (map-set cert-provenance-index { cert-id: cert-id, seq: prov-seq } { provenance-id: prov-id })
    (map-set cert-provenance-count  { cert-id: cert-id } (+ prov-seq u1))
    prov-id
  )
)

;; ============================================================
;; Appraiser management (owner only)
;; ============================================================

(define-public (register-appraiser (appraiser principal) (name (string-ascii 64)))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (> (len name) u0) ERR-INVALID-PARAM)
    (asserts! (is-none (map-get? appraisers { appraiser: appraiser })) ERR-ALREADY-REGISTERED)
    (map-set appraisers
      { appraiser: appraiser }
      {
        name:          name,
        registered-at: stacks-block-height,
        active:        true
      }
    )
    (ok true)
  )
)

(define-public (deactivate-appraiser (appraiser principal))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (match (map-get? appraisers { appraiser: appraiser })
      entry
        (begin
          (map-set appraisers { appraiser: appraiser }
            (merge entry { active: false }))
          (ok true)
        )
      ERR-APPRAISER-NOT-FOUND
    )
  )
)

(define-read-only (get-appraiser (appraiser principal))
  (map-get? appraisers { appraiser: appraiser })
)

;; ============================================================
;; Certificate issuance
;; ============================================================

;; Issue a new certificate of authenticity.
;; Callable by the contract owner or any active registered appraiser.
(define-public (issue-certificate
    (artist       (string-ascii 64))
    (title        (string-ascii 128))
    (medium       (string-ascii 64))
    (dimensions   (string-ascii 64))
    (year-created uint)
    (edition      (string-ascii 32))
    (artwork-hash (buff 32))
    (metadata-uri (string-ascii 256))
    (recipient    principal)
  )
  (let (
    (issuer  tx-sender)
    (cert-id (increment-cert-id))
  )
    (asserts! (or (is-contract-owner) (is-approved-appraiser tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (> (len artist) u0)       ERR-INVALID-PARAM)
    (asserts! (> (len title) u0)        ERR-INVALID-PARAM)
    (asserts! (> (len artwork-hash) u0) ERR-INVALID-PARAM)
    ;; Mint the NFT to the recipient
    (try! (nft-mint? art-cert cert-id recipient))
    ;; Store certificate data
    (map-set certificates
      { cert-id: cert-id }
      {
        owner:        recipient,
        artist:       artist,
        title:        title,
        medium:       medium,
        dimensions:   dimensions,
        year-created: year-created,
        edition:      edition,
        artwork-hash: artwork-hash,
        metadata-uri: metadata-uri,
        issued-by:    issuer,
        issued-at:    stacks-block-height,
        revoked:      false,
        transferable: true
      }
    )
    (map-set token-uri { cert-id: cert-id } metadata-uri)
    ;; Record initial provenance entry automatically
    (record-provenance
      cert-id
      "ownership"
      "issued"
      ""
      ""
      "Initial certificate issuance"
      issuer
    )
    (ok cert-id)
  )
)

;; ============================================================
;; SIP-009 NFT interface
;; ============================================================

(define-read-only (get-last-token-id)
  (ok (var-get last-cert-id))
)

(define-read-only (get-token-uri (cert-id uint))
  (ok (map-get? token-uri { cert-id: cert-id }))
)

(define-read-only (get-owner (cert-id uint))
  (ok (nft-get-owner? art-cert cert-id))
)

(define-public (transfer (cert-id uint) (sender principal) (recipient principal))
  (let ((cert (unwrap! (map-get? certificates { cert-id: cert-id }) ERR-CERT-NOT-FOUND)))
    (asserts! (is-eq tx-sender sender)        ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get owner cert) sender) ERR-NOT-AUTHORIZED)
    (asserts! (not (get revoked cert))        ERR-CERT-REVOKED)
    (asserts! (get transferable cert)         ERR-TRANSFER-BLOCKED)
    ;; Execute the NFT transfer
    (try! (nft-transfer? art-cert cert-id sender recipient))
    ;; Update stored owner
    (map-set certificates { cert-id: cert-id }
      (merge cert { owner: recipient }))
    ;; Record ownership-change provenance entry
    (record-provenance
      cert-id
      "ownership"
      ""
      ""
      ""
      "Ownership transferred via contract"
      tx-sender
    )
    (ok true)
  )
)

;; ============================================================
;; Certificate management
;; ============================================================

;; Revoke a certificate - only the original issuer or contract owner may revoke
(define-public (revoke-certificate (cert-id uint) (reason (string-ascii 256)))
  (let ((cert (unwrap! (map-get? certificates { cert-id: cert-id }) ERR-CERT-NOT-FOUND)))
    (asserts!
      (or (is-contract-owner) (is-eq tx-sender (get issued-by cert)))
      ERR-NOT-AUTHORIZED
    )
    (asserts! (not (get revoked cert)) ERR-CERT-REVOKED)
    (map-set certificates { cert-id: cert-id }
      (merge cert { revoked: true }))
    ;; Log revocation in provenance
    (record-provenance cert-id "ownership" "revoked" "" "" reason tx-sender)
    (ok true)
  )
)

;; Lock or unlock transfer ability - certificate owner only
(define-public (set-transferable (cert-id uint) (transferable bool))
  (let ((cert (unwrap! (map-get? certificates { cert-id: cert-id }) ERR-CERT-NOT-FOUND)))
    (asserts! (is-eq tx-sender (get owner cert)) ERR-NOT-AUTHORIZED)
    (asserts! (not (get revoked cert))            ERR-CERT-REVOKED)
    (map-set certificates { cert-id: cert-id }
      (merge cert { transferable: transferable }))
    (ok true)
  )
)

;; Update the metadata URI - issuer or contract owner only
(define-public (update-metadata-uri (cert-id uint) (new-uri (string-ascii 256)))
  (let ((cert (unwrap! (map-get? certificates { cert-id: cert-id }) ERR-CERT-NOT-FOUND)))
    (asserts!
      (or (is-contract-owner) (is-eq tx-sender (get issued-by cert)))
      ERR-NOT-AUTHORIZED
    )
    (asserts! (not (get revoked cert)) ERR-CERT-REVOKED)
    (asserts! (> (len new-uri) u0)     ERR-INVALID-PARAM)
    (map-set certificates { cert-id: cert-id }
      (merge cert { metadata-uri: new-uri }))
    (map-set token-uri { cert-id: cert-id } new-uri)
    (ok true)
  )
)

;; ============================================================
;; Provenance recording
;; ============================================================

;; Add a provenance entry to a certificate.
;; Callable by: certificate owner, original issuer, registered appraiser, or contract owner.
(define-public (add-provenance-entry
    (cert-id    uint)
    (entry-type (string-ascii 16))
    (from-party (string-ascii 64))
    (to-party   (string-ascii 64))
    (location   (string-ascii 128))
    (notes      (string-ascii 256))
  )
  (let ((cert (unwrap! (map-get? certificates { cert-id: cert-id }) ERR-CERT-NOT-FOUND)))
    (asserts! (not (get revoked cert)) ERR-CERT-REVOKED)
    (asserts!
      (or
        (is-contract-owner)
        (is-eq tx-sender (get owner cert))
        (is-eq tx-sender (get issued-by cert))
        (is-approved-appraiser tx-sender)
      )
      ERR-NOT-AUTHORIZED
    )
    (asserts! (> (len entry-type) u0) ERR-INVALID-PARAM)
    (ok (record-provenance cert-id entry-type from-party to-party location notes tx-sender))
  )
)

;; ============================================================
;; Appraisal recording
;; ============================================================

;; Add an appraisal record to a certificate - registered appraisers only
(define-public (add-appraisal
    (cert-id       uint)
    (valuation-usd uint)
    (notes         (string-ascii 256))
  )
  (let ((cert (unwrap! (map-get? certificates { cert-id: cert-id }) ERR-CERT-NOT-FOUND)))
    (asserts! (is-approved-appraiser tx-sender) ERR-NOT-APPRAISER)
    (asserts! (not (get revoked cert))           ERR-CERT-REVOKED)
    (let (
      (appraiser-data (unwrap! (map-get? appraisers { appraiser: tx-sender }) ERR-APPRAISER-NOT-FOUND))
      (appraisal-id   (+ (default-to u0 (map-get? appraisal-count { cert-id: cert-id })) u1))
    )
      (map-set appraisals
        { cert-id: cert-id, appraisal-id: appraisal-id }
        {
          appraiser:      tx-sender,
          appraiser-name: (get name appraiser-data),
          valuation-usd:  valuation-usd,
          appraised-at:   stacks-block-height,
          notes:          notes
        }
      )
      (map-set appraisal-count { cert-id: cert-id } appraisal-id)
      (ok appraisal-id)
    )
  )
)

;; ============================================================
;; Read-only queries
;; ============================================================

(define-read-only (get-certificate (cert-id uint))
  (map-get? certificates { cert-id: cert-id })
)

(define-read-only (get-certificate-status (cert-id uint))
  (match (map-get? certificates { cert-id: cert-id })
    cert (ok {
      cert-id:      cert-id,
      owner:        (get owner cert),
      revoked:      (get revoked cert),
      transferable: (get transferable cert),
      issued-at:    (get issued-at cert),
      issued-by:    (get issued-by cert)
    })
    ERR-CERT-NOT-FOUND
  )
)

(define-read-only (get-provenance-entry (provenance-id uint))
  (map-get? provenance-entries { provenance-id: provenance-id })
)

;; Retrieve a provenance entry by certificate ID and sequential index (0-based)
(define-read-only (get-provenance-by-seq (cert-id uint) (seq uint))
  (match (map-get? cert-provenance-index { cert-id: cert-id, seq: seq })
    idx (map-get? provenance-entries { provenance-id: (get provenance-id idx) })
    none
  )
)

(define-read-only (get-provenance-count (cert-id uint))
  (default-to u0 (map-get? cert-provenance-count { cert-id: cert-id }))
)

(define-read-only (get-appraisal (cert-id uint) (appraisal-id uint))
  (map-get? appraisals { cert-id: cert-id, appraisal-id: appraisal-id })
)

(define-read-only (get-appraisal-count (cert-id uint))
  (default-to u0 (map-get? appraisal-count { cert-id: cert-id }))
)

(define-read-only (get-total-certificates)
  (var-get last-cert-id)
)

;; Verify that a supplied hash matches the on-chain artwork hash for a certificate
(define-read-only (verify-artwork-hash (cert-id uint) (claimed-hash (buff 32)))
  (match (map-get? certificates { cert-id: cert-id })
    cert (ok {
      cert-id: cert-id,
      matches: (is-eq (get artwork-hash cert) claimed-hash),
      revoked: (get revoked cert)
    })
    ERR-CERT-NOT-FOUND
  )
)

;; Return key authenticity fields for quick on-chain verification
(define-read-only (authenticate-certificate (cert-id uint))
  (match (map-get? certificates { cert-id: cert-id })
    cert (ok {
      cert-id:      cert-id,
      artist:       (get artist cert),
      title:        (get title cert),
      edition:      (get edition cert),
      year-created: (get year-created cert),
      artwork-hash: (get artwork-hash cert),
      issued-by:    (get issued-by cert),
      issued-at:    (get issued-at cert),
      revoked:      (get revoked cert),
      valid:        (not (get revoked cert))
    })
    ERR-CERT-NOT-FOUND
  )
)

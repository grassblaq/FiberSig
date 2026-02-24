;; FiberSig
;; Issues NFTs for fiber optic cable segments.
;; Immutable on-chain QA records tied to manufacturing telemetry at the unit level.

;; ============================================================
;; Constants
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)

(define-constant ERR-NOT-OWNER             (err u100))
(define-constant ERR-NOT-AUTHORIZED        (err u101))
(define-constant ERR-TOKEN-NOT-FOUND       (err u102))
(define-constant ERR-ALREADY-MINTED        (err u103))
(define-constant ERR-INVALID-SEGMENT-ID    (err u104))
(define-constant ERR-QA-ALREADY-RECORDED   (err u105))
(define-constant ERR-INVALID-PARAMS        (err u106))
(define-constant ERR-TRANSFER-NOT-ALLOWED  (err u107))
(define-constant ERR-NOT-TOKEN-OWNER       (err u108))

;; ============================================================
;; NFT definition (SIP-009)
;; ============================================================

(define-non-fungible-token fiber-segment uint)

;; ============================================================
;; Data variables
;; ============================================================

(define-data-var last-token-id uint u0)
(define-data-var base-uri (string-ascii 256) "https://fibersig.io/meta/")

;; ============================================================
;; Approved operators (can mint and record QA on behalf of owner)
;; ============================================================

(define-map approved-operators principal bool)

;; ============================================================
;; Segment index: segment-id string -> token-id
;; Prevents double-minting the same physical segment
;; ============================================================

(define-map segment-index (string-ascii 64) uint)

;; ============================================================
;; Core NFT metadata - set once at mint, immutable afterward
;; ============================================================

(define-map token-metadata
  uint
  {
    segment-id:        (string-ascii 64),  ;; unique physical segment identifier
    batch-id:          (string-ascii 32),  ;; manufacturing batch
    length-m:          uint,               ;; cable length in meters (scaled x100 for 2 decimal places)
    core-count:        uint,               ;; number of fiber cores
    wavelength-nm:     uint,               ;; design wavelength in nanometers
    manufacture-block: uint,               ;; stacks block height at mint time
    minted-by:         principal           ;; operator that minted this token
  }
)

;; ============================================================
;; Manufacturing telemetry - immutable QA record per token.
;; Written exactly once by an approved operator; never overwritten.
;; ============================================================

(define-map qa-records
  uint
  {
    attenuation-db-km:  uint,     ;; attenuation in dB/km (scaled x1000, e.g. 350 = 0.350 dB/km)
    bandwidth-mhz-km:   uint,     ;; bandwidth in MHz*km (scaled x10)
    tensile-strength-n: uint,     ;; tensile strength in Newtons
    jacket-od-um:       uint,     ;; outer jacket diameter in micrometers
    pass:               bool,     ;; overall QA pass/fail verdict
    inspector:          principal, ;; principal that submitted the QA record
    inspection-block:   uint,     ;; stacks block height at inspection time
    grade:              (string-ascii 16),  ;; e.g. "G.652.D", "OM4", "OS2"
    notes:              (string-ascii 256)  ;; free-form inspection notes
  }
)

;; ============================================================
;; Transfer lock - token owner can lock to prevent transfers
;; ============================================================

(define-map transfer-locked uint bool)

;; ============================================================
;; Private helpers
;; ============================================================

(define-private (is-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (is-approved-operator)
  (default-to false (map-get? approved-operators tx-sender))
)

(define-private (is-authorized-minter)
  (or (is-owner) (is-approved-operator))
)

(define-private (token-exists (token-id uint))
  (is-some (nft-get-owner? fiber-segment token-id))
)

;; ============================================================
;; SIP-009 read-only functions
;; ============================================================

(define-read-only (get-last-token-id)
  (ok (var-get last-token-id))
)

(define-read-only (get-token-uri (token-id uint))
  (if (token-exists token-id)
    (ok (some (var-get base-uri)))
    (ok none)
  )
)

(define-read-only (get-owner (token-id uint))
  (ok (nft-get-owner? fiber-segment token-id))
)

;; ============================================================
;; SIP-009 transfer
;; ============================================================

(define-public (transfer (token-id uint) (sender principal) (recipient principal))
  (begin
    (asserts! (is-eq tx-sender sender)                                         ERR-NOT-AUTHORIZED)
    (asserts! (not (default-to false (map-get? transfer-locked token-id)))     ERR-TRANSFER-NOT-ALLOWED)
    (asserts! (is-eq (some sender) (nft-get-owner? fiber-segment token-id))    ERR-NOT-TOKEN-OWNER)
    (nft-transfer? fiber-segment token-id sender recipient)
  )
)

;; ============================================================
;; Operator management
;; ============================================================

(define-public (set-operator (operator principal) (approved bool))
  (begin
    (asserts! (is-owner) ERR-NOT-OWNER)
    (map-set approved-operators operator approved)
    (ok true)
  )
)

(define-read-only (get-operator-status (operator principal))
  (ok (default-to false (map-get? approved-operators operator)))
)

;; ============================================================
;; Mint a new fiber segment NFT
;; Only contract owner or approved operators may call this.
;; segment-id must be unique across all previously minted tokens.
;; ============================================================

(define-public (mint-segment
    (segment-id    (string-ascii 64))
    (batch-id      (string-ascii 32))
    (length-m      uint)
    (core-count    uint)
    (wavelength-nm uint)
    (recipient     principal))
  (let
    ((next-id (+ (var-get last-token-id) u1)))
    ;; Authorization
    (asserts! (is-authorized-minter) ERR-NOT-AUTHORIZED)
    ;; Input validation
    (asserts! (> (len segment-id) u0)     ERR-INVALID-SEGMENT-ID)
    (asserts! (> (len batch-id) u0)       ERR-INVALID-PARAMS)
    (asserts! (> length-m u0)             ERR-INVALID-PARAMS)
    (asserts! (> core-count u0)           ERR-INVALID-PARAMS)
    (asserts! (> wavelength-nm u0)        ERR-INVALID-PARAMS)
    ;; Enforce physical uniqueness - each real-world segment can only be minted once
    (asserts! (is-none (map-get? segment-index segment-id)) ERR-ALREADY-MINTED)
    ;; Mint the NFT to recipient
    (try! (nft-mint? fiber-segment next-id recipient))
    ;; Store immutable metadata
    (map-set token-metadata next-id
      {
        segment-id:        segment-id,
        batch-id:          batch-id,
        length-m:          length-m,
        core-count:        core-count,
        wavelength-nm:     wavelength-nm,
        manufacture-block: stacks-block-height,
        minted-by:         tx-sender
      }
    )
    ;; Index segment-id -> token-id for reverse lookups
    (map-set segment-index segment-id next-id)
    ;; Advance the global counter
    (var-set last-token-id next-id)
    (ok next-id)
  )
)

;; ============================================================
;; Record QA telemetry
;; Immutable: each token may have at most one QA record.
;; Once written this record cannot be changed or deleted.
;; ============================================================

(define-public (record-qa
    (token-id           uint)
    (attenuation-db-km  uint)
    (bandwidth-mhz-km   uint)
    (tensile-strength-n uint)
    (jacket-od-um       uint)
    (pass               bool)
    (grade              (string-ascii 16))
    (notes              (string-ascii 256)))
  (begin
    ;; Authorization: owner or approved operator
    (asserts! (is-authorized-minter) ERR-NOT-AUTHORIZED)
    ;; Token must exist
    (asserts! (token-exists token-id) ERR-TOKEN-NOT-FOUND)
    ;; Immutability guard - reject if a QA record already exists
    (asserts! (is-none (map-get? qa-records token-id)) ERR-QA-ALREADY-RECORDED)
    ;; Basic sanity checks on telemetry values
    (asserts! (> attenuation-db-km u0) ERR-INVALID-PARAMS)
    (asserts! (> jacket-od-um u0)      ERR-INVALID-PARAMS)
    ;; Persist the QA record permanently
    (map-set qa-records token-id
      {
        attenuation-db-km:  attenuation-db-km,
        bandwidth-mhz-km:   bandwidth-mhz-km,
        tensile-strength-n: tensile-strength-n,
        jacket-od-um:       jacket-od-um,
        pass:               pass,
        inspector:          tx-sender,
        inspection-block:   stacks-block-height,
        grade:              grade,
        notes:              notes
      }
    )
    (ok true)
  )
)

;; ============================================================
;; Transfer lock - only the current token owner may toggle
;; ============================================================

(define-public (set-transfer-lock (token-id uint) (locked bool))
  (begin
    (asserts! (is-eq (some tx-sender) (nft-get-owner? fiber-segment token-id))
              ERR-NOT-TOKEN-OWNER)
    (map-set transfer-locked token-id locked)
    (ok true)
  )
)

;; ============================================================
;; Admin: update the base URI used for token metadata resolution
;; ============================================================

(define-public (set-base-uri (new-uri (string-ascii 256)))
  (begin
    (asserts! (is-owner) ERR-NOT-OWNER)
    (var-set base-uri new-uri)
    (ok true)
  )
)

;; ============================================================
;; Read-only queries
;; ============================================================

(define-read-only (get-token-metadata (token-id uint))
  (ok (map-get? token-metadata token-id))
)

(define-read-only (get-qa-record (token-id uint))
  (ok (map-get? qa-records token-id))
)

;; Look up a token ID by its physical segment identifier string
(define-read-only (get-token-by-segment-id (segment-id (string-ascii 64)))
  (ok (map-get? segment-index segment-id))
)

(define-read-only (is-transfer-locked (token-id uint))
  (ok (default-to false (map-get? transfer-locked token-id)))
)

(define-read-only (has-qa-record (token-id uint))
  (ok (is-some (map-get? qa-records token-id)))
)

;; Convenience: return all data for a single token in one call
(define-read-only (get-full-record (token-id uint))
  (ok {
    metadata:  (map-get? token-metadata token-id),
    qa-record: (map-get? qa-records token-id),
    owner:     (nft-get-owner? fiber-segment token-id),
    locked:    (default-to false (map-get? transfer-locked token-id))
  })
)

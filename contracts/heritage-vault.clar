;; HeritageFi - Blockchain Cultural Heritage Vault
;; A decentralized system for tokenizing and preserving cultural heritage assets

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-input (err u104))
(define-constant err-asset-frozen (err u105))
(define-constant err-not-authenticated (err u106))
(define-constant err-vault-not-found (err u107))
(define-constant err-invalid-transfer (err u108))
(define-constant err-not-custodian (err u109))
(define-constant err-asset-in-vault (err u110))

;; Data Variables
(define-data-var asset-counter uint u0)
(define-data-var vault-counter uint u0)
(define-data-var provenance-counter uint u0)
(define-data-var total-assets-registered uint u0)
(define-data-var total-vaults-created uint u0)
(define-data-var platform-fee-percentage uint u250) ;; 2.5% in basis points

;; Data Maps

;; Heritage Asset Structure
(define-map heritage-assets
  { asset-id: uint }
  {
    name: (string-ascii 100),
    description: (string-utf8 500),
    origin: (string-ascii 100),
    era: (string-ascii 50),
    category: (string-ascii 50),
    custodian: principal,
    creator: principal,
    is-authenticated: bool,
    authentication-date: uint,
    authenticator: (optional principal),
    estimated-value: uint,
    is-frozen: bool,
    registration-block: uint,
    last-updated: uint,
    metadata-uri: (string-ascii 256),
    current-vault: (optional uint)
  }
)

;; Vault Structure for Institutional Collections
(define-map heritage-vaults
  { vault-id: uint }
  {
    name: (string-ascii 100),
    description: (string-utf8 300),
    institution: principal,
    is-public: bool,
    created-at: uint,
    asset-count: uint,
    total-value: uint,
    vault-type: (string-ascii 50)
  }
)

;; Provenance Records
(define-map provenance-records
  { record-id: uint }
  {
    asset-id: uint,
    from-custodian: principal,
    to-custodian: principal,
    transfer-date: uint,
    transfer-reason: (string-ascii 200),
    verified: bool
  }
)

;; Asset to Provenance Mapping
(define-map asset-provenance-list
  { asset-id: uint }
  { record-ids: (list 50 uint) }
)

;; Vault Asset Membership
(define-map vault-assets
  { vault-id: uint, asset-id: uint }
  { added-at: uint, added-by: principal }
)

;; Authenticator Authorization
(define-map authorized-authenticators
  { authenticator: principal }
  { authorized: bool, authorized-at: uint, authorized-by: principal }
)

;; Asset Transfer Approvals
(define-map transfer-approvals
  { asset-id: uint, approved-recipient: principal }
  { approved-by: principal, approved-at: uint, expires-at: uint }
)

;; Custodian Asset Count
(define-map custodian-assets
  { custodian: principal }
  { asset-count: uint }
)

;; Asset Authentication History
(define-map authentication-history
  { asset-id: uint, auth-index: uint }
  { authenticator: principal, authenticated-at: uint, notes: (string-ascii 200) }
)

;; Private Functions

(define-private (increment-asset-counter)
  (let ((current (var-get asset-counter)))
    (var-set asset-counter (+ current u1))
    current
  )
)

(define-private (increment-vault-counter)
  (let ((current (var-get vault-counter)))
    (var-set vault-counter (+ current u1))
    current
  )
)

(define-private (increment-provenance-counter)
  (let ((current (var-get provenance-counter)))
    (var-set provenance-counter (+ current u1))
    current
  )
)

(define-private (is-asset-custodian (asset-id uint) (caller principal))
  (match (map-get? heritage-assets { asset-id: asset-id })
    asset (is-eq (get custodian asset) caller)
    false
  )
)

(define-private (increment-custodian-count (custodian principal))
  (let (
    (current-count (default-to { asset-count: u0 } 
                    (map-get? custodian-assets { custodian: custodian })))
  )
    (map-set custodian-assets 
      { custodian: custodian }
      { asset-count: (+ (get asset-count current-count) u1) }
    )
  )
)

(define-private (decrement-custodian-count (custodian principal))
  (let (
    (current-count (default-to { asset-count: u0 } 
                    (map-get? custodian-assets { custodian: custodian })))
  )
    (map-set custodian-assets 
      { custodian: custodian }
      { asset-count: (if (> (get asset-count current-count) u0)
                        (- (get asset-count current-count) u1)
                        u0) }
    )
  )
)

;; Public Functions

;; Register a new heritage asset
(define-public (register-heritage-asset 
    (name (string-ascii 100))
    (description (string-utf8 500))
    (origin (string-ascii 100))
    (era (string-ascii 50))
    (category (string-ascii 50))
    (estimated-value uint)
    (metadata-uri (string-ascii 256))
  )
  (let (
    (new-asset-id (increment-asset-counter))
  )
    (asserts! (> (len name) u0) err-invalid-input)
    (asserts! (> (len origin) u0) err-invalid-input)
    
    (map-set heritage-assets
      { asset-id: new-asset-id }
      {
        name: name,
        description: description,
        origin: origin,
        era: era,
        category: category,
        custodian: tx-sender,
        creator: tx-sender,
        is-authenticated: false,
        authentication-date: u0,
        authenticator: none,
        estimated-value: estimated-value,
        is-frozen: false,
        registration-block: stacks-block-height,
        last-updated: stacks-block-height,
        metadata-uri: metadata-uri,
        current-vault: none
      }
    )
    
    (map-set asset-provenance-list
      { asset-id: new-asset-id }
      { record-ids: (list) }
    )
    
    (increment-custodian-count tx-sender)
    (var-set total-assets-registered (+ (var-get total-assets-registered) u1))
    
    (ok new-asset-id)
  )
)

;; Create a new heritage vault
(define-public (create-vault
    (name (string-ascii 100))
    (description (string-utf8 300))
    (vault-type (string-ascii 50))
    (is-public bool)
  )
  (let (
    (new-vault-id (increment-vault-counter))
  )
    (asserts! (> (len name) u0) err-invalid-input)
    
    (map-set heritage-vaults
      { vault-id: new-vault-id }
      {
        name: name,
        description: description,
        institution: tx-sender,
        is-public: is-public,
        created-at: stacks-block-height,
        asset-count: u0,
        total-value: u0,
        vault-type: vault-type
      }
    )
    
    (var-set total-vaults-created (+ (var-get total-vaults-created) u1))
    
    (ok new-vault-id)
  )
)

;; Authenticate an asset
(define-public (authenticate-asset (asset-id uint) (notes (string-ascii 200)))
  (let (
    (asset (unwrap! (map-get? heritage-assets { asset-id: asset-id }) err-not-found))
    (auth-status (default-to { authorized: false, authorized-at: u0, authorized-by: contract-owner }
                  (map-get? authorized-authenticators { authenticator: tx-sender })))
  )
    (asserts! (get authorized auth-status) err-unauthorized)
    (asserts! (not (get is-frozen asset)) err-asset-frozen)
    
    (map-set heritage-assets
      { asset-id: asset-id }
      (merge asset {
        is-authenticated: true,
        authentication-date: stacks-block-height,
        authenticator: (some tx-sender),
        last-updated: stacks-block-height
      })
    )
    
    (map-set authentication-history
      { asset-id: asset-id, auth-index: u0 }
      { authenticator: tx-sender, authenticated-at: stacks-block-height, notes: notes }
    )
    
    (ok true)
  )
)

;; Add asset to vault
(define-public (add-asset-to-vault (asset-id uint) (vault-id uint))
  (let (
    (asset (unwrap! (map-get? heritage-assets { asset-id: asset-id }) err-not-found))
    (vault (unwrap! (map-get? heritage-vaults { vault-id: vault-id }) err-vault-not-found))
  )
    (asserts! (is-eq (get custodian asset) tx-sender) err-not-custodian)
    (asserts! (is-none (get current-vault asset)) err-asset-in-vault)
    (asserts! (not (get is-frozen asset)) err-asset-frozen)
    
    (map-set vault-assets
      { vault-id: vault-id, asset-id: asset-id }
      { added-at: stacks-block-height, added-by: tx-sender }
    )
    
    (map-set heritage-assets
      { asset-id: asset-id }
      (merge asset { current-vault: (some vault-id), last-updated: stacks-block-height })
    )
    
    (map-set heritage-vaults
      { vault-id: vault-id }
      (merge vault {
        asset-count: (+ (get asset-count vault) u1),
        total-value: (+ (get total-value vault) (get estimated-value asset))
      })
    )
    
    (ok true)
  )
)

;; Transfer asset custody
(define-public (transfer-asset-custody 
    (asset-id uint) 
    (new-custodian principal)
    (transfer-reason (string-ascii 200))
  )
  (let (
    (asset (unwrap! (map-get? heritage-assets { asset-id: asset-id }) err-not-found))
    (old-custodian (get custodian asset))
    (provenance-id (increment-provenance-counter))
  )
    (asserts! (is-eq old-custodian tx-sender) err-not-custodian)
    (asserts! (not (get is-frozen asset)) err-asset-frozen)
    (asserts! (not (is-eq old-custodian new-custodian)) err-invalid-transfer)
    
    ;; Update asset custodian
    (map-set heritage-assets
      { asset-id: asset-id }
      (merge asset {
        custodian: new-custodian,
        last-updated: stacks-block-height,
        current-vault: none
      })
    )
    
    ;; Record provenance
    (map-set provenance-records
      { record-id: provenance-id }
      {
        asset-id: asset-id,
        from-custodian: old-custodian,
        to-custodian: new-custodian,
        transfer-date: stacks-block-height,
        transfer-reason: transfer-reason,
        verified: true
      }
    )
    
    ;; Update provenance list
    (let (
      (current-list (default-to { record-ids: (list) }
                      (map-get? asset-provenance-list { asset-id: asset-id })))
      (updated-list (unwrap! (as-max-len? 
                              (append (get record-ids current-list) provenance-id) 
                              u50) 
                              err-invalid-input))
    )
      (map-set asset-provenance-list
        { asset-id: asset-id }
        { record-ids: updated-list }
      )
    )
    
    ;; Update custodian counts
    (decrement-custodian-count old-custodian)
    (increment-custodian-count new-custodian)
    
    (ok provenance-id)
  )
)

;; Authorize an authenticator
(define-public (authorize-authenticator (authenticator principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set authorized-authenticators
      { authenticator: authenticator }
      { authorized: true, authorized-at: stacks-block-height, authorized-by: tx-sender }
    )
    (ok true)
  )
)

;; Revoke authenticator authorization
(define-public (revoke-authenticator (authenticator principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set authorized-authenticators
      { authenticator: authenticator }
      { authorized: false, authorized-at: stacks-block-height, authorized-by: tx-sender }
    )
    (ok true)
  )
)

;; Freeze an asset (dispute resolution)
(define-public (freeze-asset (asset-id uint))
  (let (
    (asset (unwrap! (map-get? heritage-assets { asset-id: asset-id }) err-not-found))
  )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set heritage-assets
      { asset-id: asset-id }
      (merge asset { is-frozen: true, last-updated: stacks-block-height })
    )
    (ok true)
  )
)

;; Unfreeze an asset
(define-public (unfreeze-asset (asset-id uint))
  (let (
    (asset (unwrap! (map-get? heritage-assets { asset-id: asset-id }) err-not-found))
  )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set heritage-assets
      { asset-id: asset-id }
      (merge asset { is-frozen: false, last-updated: stacks-block-height })
    )
    (ok true)
  )
)

;; Update asset metadata
(define-public (update-asset-metadata
    (asset-id uint)
    (description (string-utf8 500))
    (estimated-value uint)
    (metadata-uri (string-ascii 256))
  )
  (let (
    (asset (unwrap! (map-get? heritage-assets { asset-id: asset-id }) err-not-found))
  )
    (asserts! (is-eq (get custodian asset) tx-sender) err-not-custodian)
    (asserts! (not (get is-frozen asset)) err-asset-frozen)
    
    (map-set heritage-assets
      { asset-id: asset-id }
      (merge asset {
        description: description,
        estimated-value: estimated-value,
        metadata-uri: metadata-uri,
        last-updated: stacks-block-height
      })
    )
    (ok true)
  )
)

;; Transfer vault ownership
(define-public (transfer-vault-ownership (vault-id uint) (new-institution principal))
  (let (
    (vault (unwrap! (map-get? heritage-vaults { vault-id: vault-id }) err-vault-not-found))
  )
    (asserts! (is-eq (get institution vault) tx-sender) err-unauthorized)
    (map-set heritage-vaults
      { vault-id: vault-id }
      (merge vault { institution: new-institution })
    )
    (ok true)
  )
)

;; Update vault visibility
(define-public (update-vault-visibility (vault-id uint) (is-public bool))
  (let (
    (vault (unwrap! (map-get? heritage-vaults { vault-id: vault-id }) err-vault-not-found))
  )
    (asserts! (is-eq (get institution vault) tx-sender) err-unauthorized)
    (map-set heritage-vaults
      { vault-id: vault-id }
      (merge vault { is-public: is-public })
    )
    (ok true)
  )
)

;; Update platform fee
(define-public (update-platform-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee u1000) err-invalid-input) ;; Max 10%
    (var-set platform-fee-percentage new-fee)
    (ok true)
  )
)

;; Read-only Functions

(define-read-only (get-asset-details (asset-id uint))
  (ok (unwrap! (map-get? heritage-assets { asset-id: asset-id }) err-not-found))
)

(define-read-only (get-vault-details (vault-id uint))
  (ok (unwrap! (map-get? heritage-vaults { vault-id: vault-id }) err-vault-not-found))
)

(define-read-only (get-provenance-record (record-id uint))
  (ok (unwrap! (map-get? provenance-records { record-id: record-id }) err-not-found))
)

(define-read-only (get-asset-provenance-list (asset-id uint))
  (ok (default-to { record-ids: (list) } 
      (map-get? asset-provenance-list { asset-id: asset-id })))
)

(define-read-only (is-authenticator-authorized (authenticator principal))
  (ok (default-to { authorized: false, authorized-at: u0, authorized-by: contract-owner }
      (map-get? authorized-authenticators { authenticator: authenticator })))
)

(define-read-only (get-custodian-asset-count (custodian principal))
  (ok (default-to { asset-count: u0 }
      (map-get? custodian-assets { custodian: custodian })))
)

(define-read-only (is-asset-in-vault (vault-id uint) (asset-id uint))
  (ok (is-some (map-get? vault-assets { vault-id: vault-id, asset-id: asset-id })))
)

(define-read-only (get-authentication-record (asset-id uint) (auth-index uint))
  (ok (map-get? authentication-history { asset-id: asset-id, auth-index: auth-index }))
)

(define-read-only (get-platform-stats)
  (ok {
    total-assets: (var-get total-assets-registered),
    total-vaults: (var-get total-vaults-created),
    asset-counter: (var-get asset-counter),
    vault-counter: (var-get vault-counter),
    provenance-counter: (var-get provenance-counter),
    platform-fee: (var-get platform-fee-percentage)
  })
)

(define-read-only (verify-asset-authenticity (asset-id uint))
  (let (
    (asset (unwrap! (map-get? heritage-assets { asset-id: asset-id }) err-not-found))
  )
    (ok {
      is-authenticated: (get is-authenticated asset),
      authentication-date: (get authentication-date asset),
      authenticator: (get authenticator asset)
    })
  )
)

(define-read-only (get-asset-custodian (asset-id uint))
  (let (
    (asset (unwrap! (map-get? heritage-assets { asset-id: asset-id }) err-not-found))
  )
    (ok (get custodian asset))
  )
)

(define-read-only (get-vault-asset-count (vault-id uint))
  (let (
    (vault (unwrap! (map-get? heritage-vaults { vault-id: vault-id }) err-vault-not-found))
  )
    (ok (get asset-count vault))
  )
)

(define-read-only (get-contract-owner)
  (ok contract-owner)
)

;; title: heritage-vault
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


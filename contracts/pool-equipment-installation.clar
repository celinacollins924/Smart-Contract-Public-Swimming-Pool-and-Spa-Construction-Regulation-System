;; Pool Equipment Installation Contract
;; Regulates installation of pumps, heaters, and filtration systems

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-NOT-CERTIFIED (err u201))
(define-constant ERR-INVALID-EQUIPMENT (err u202))
(define-constant ERR-INSTALLATION-EXISTS (err u203))
(define-constant ERR-INVALID-INPUT (err u204))
(define-constant ERR-EQUIPMENT-NOT-APPROVED (err u205))

;; Data Variables
(define-data-var next-installation-id uint u1)
(define-data-var equipment-authority principal CONTRACT-OWNER)

;; Data Maps
(define-map certified-installers
  { installer: principal }
  {
    certification-id: uint,
    specializations: (list 10 (string-ascii 30)),
    certification-date: uint,
    expiry-date: uint,
    is-active: bool,
    installations-completed: uint
  }
)

(define-map approved-equipment
  { equipment-id: uint }
  {
    manufacturer: (string-ascii 50),
    model: (string-ascii 50),
    equipment-type: (string-ascii 30),
    safety-rating: uint,
    efficiency-rating: uint,
    is-approved: bool
  }
)

(define-map equipment-installations
  { installation-id: uint }
  {
    installer: principal,
    project-address: (string-ascii 100),
    equipment-id: uint,
    installation-date: uint,
    inspection-status: (string-ascii 20),
    warranty-period: uint,
    maintenance-schedule: uint
  }
)

(define-map installation-permits
  { permit-id: uint }
  {
    installer: principal,
    project-address: (string-ascii 100),
    equipment-list: (list 20 uint),
    permit-date: uint,
    status: (string-ascii 20)
  }
)

;; Private Functions
(define-private (is-equipment-authority (caller principal))
  (is-eq caller (var-get equipment-authority))
)

(define-private (is-installer-certified (installer principal))
  (match (map-get? certified-installers { installer: installer })
    installer-data
    (and
      (get is-active installer-data)
      (> (get expiry-date installer-data) block-height)
    )
    false
  )
)

(define-private (is-equipment-approved (equipment-id uint))
  (match (map-get? approved-equipment { equipment-id: equipment-id })
    equipment-data
    (get is-approved equipment-data)
    false
  )
)

;; Public Functions

;; Apply for installer certification
(define-public (apply-for-certification (specializations (list 10 (string-ascii 30))))
  (let
    (
      (cert-id (var-get next-installation-id))
      (current-height block-height)
      (expiry-date (+ current-height u52560)) ;; ~1 year in blocks
    )
    (asserts! (> (len specializations) u0) ERR-INVALID-INPUT)

    (map-set certified-installers
      { installer: tx-sender }
      {
        certification-id: cert-id,
        specializations: specializations,
        certification-date: current-height,
        expiry-date: expiry-date,
        is-active: true,
        installations-completed: u0
      }
    )

    (var-set next-installation-id (+ cert-id u1))
    (ok cert-id)
  )
)

;; Approve equipment for installation
(define-public (approve-equipment (manufacturer (string-ascii 50)) (model (string-ascii 50)) (equipment-type (string-ascii 30)) (safety-rating uint) (efficiency-rating uint))
  (let
    (
      (equipment-id (var-get next-installation-id))
    )
    (asserts! (is-equipment-authority tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (and (>= safety-rating u1) (<= safety-rating u5)) ERR-INVALID-INPUT)
    (asserts! (and (>= efficiency-rating u1) (<= efficiency-rating u5)) ERR-INVALID-INPUT)

    (map-set approved-equipment
      { equipment-id: equipment-id }
      {
        manufacturer: manufacturer,
        model: model,
        equipment-type: equipment-type,
        safety-rating: safety-rating,
        efficiency-rating: efficiency-rating,
        is-approved: true
      }
    )

    (var-set next-installation-id (+ equipment-id u1))
    (ok equipment-id)
  )
)

;; Request installation permit
(define-public (request-installation-permit (project-address (string-ascii 100)) (equipment-list (list 20 uint)))
  (let
    (
      (permit-id (var-get next-installation-id))
      (current-height block-height)
    )
    (asserts! (is-installer-certified tx-sender) ERR-NOT-CERTIFIED)
    (asserts! (> (len project-address) u0) ERR-INVALID-INPUT)
    (asserts! (> (len equipment-list) u0) ERR-INVALID-INPUT)

    (map-set installation-permits
      { permit-id: permit-id }
      {
        installer: tx-sender,
        project-address: project-address,
        equipment-list: equipment-list,
        permit-date: current-height,
        status: "pending"
      }
    )

    (var-set next-installation-id (+ permit-id u1))
    (ok permit-id)
  )
)

;; Record equipment installation
(define-public (record-installation (project-address (string-ascii 100)) (equipment-id uint) (warranty-blocks uint))
  (let
    (
      (installation-id (var-get next-installation-id))
      (current-height block-height)
      (maintenance-interval u4380) ;; ~1 month in blocks
    )
    (asserts! (is-installer-certified tx-sender) ERR-NOT-CERTIFIED)
    (asserts! (is-equipment-approved equipment-id) ERR-EQUIPMENT-NOT-APPROVED)
    (asserts! (> warranty-blocks u0) ERR-INVALID-INPUT)

    (map-set equipment-installations
      { installation-id: installation-id }
      {
        installer: tx-sender,
        project-address: project-address,
        equipment-id: equipment-id,
        installation-date: current-height,
        inspection-status: "pending",
        warranty-period: warranty-blocks,
        maintenance-schedule: maintenance-interval
      }
    )

    ;; Update installer's completion count
    (match (map-get? certified-installers { installer: tx-sender })
      installer-data
      (map-set certified-installers
        { installer: tx-sender }
        (merge installer-data { installations-completed: (+ (get installations-completed installer-data) u1) })
      )
      false
    )

    (var-set next-installation-id (+ installation-id u1))
    (ok installation-id)
  )
)

;; Update installation inspection status
(define-public (update-inspection-status (installation-id uint) (new-status (string-ascii 20)))
  (let
    (
      (installation-data (unwrap! (map-get? equipment-installations { installation-id: installation-id }) ERR-INVALID-INPUT))
    )
    (asserts! (is-equipment-authority tx-sender) ERR-NOT-AUTHORIZED)

    (map-set equipment-installations
      { installation-id: installation-id }
      (merge installation-data { inspection-status: new-status })
    )

    (ok true)
  )
)

;; Read-only Functions

;; Get installer certification
(define-read-only (get-installer-certification (installer principal))
  (map-get? certified-installers { installer: installer })
)

;; Get equipment approval info
(define-read-only (get-equipment-info (equipment-id uint))
  (map-get? approved-equipment { equipment-id: equipment-id })
)

;; Get installation details
(define-read-only (get-installation-details (installation-id uint))
  (map-get? equipment-installations { installation-id: installation-id })
)

;; Get installation permit
(define-read-only (get-installation-permit (permit-id uint))
  (map-get? installation-permits { permit-id: permit-id })
)

;; Check if installer is certified
(define-read-only (is-certified-installer (installer principal))
  (is-installer-certified installer)
)

;; title: emergency-override-protocol
;; version: 1.0.0
;; summary: Allows critical notifications through based on sender patterns
;; description: Manages emergency contact allowlist with priority-based filtering for focus sessions

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-not-authorized (err u200))
(define-constant err-contact-not-found (err u201))
(define-constant err-contact-already-exists (err u202))
(define-constant err-invalid-priority (err u203))
(define-constant err-max-contacts-reached (err u204))
(define-constant err-user-not-initialized (err u205))
(define-constant err-invalid-pattern (err u206))
(define-constant err-override-denied (err u207))
(define-constant err-cooldown-active (err u208))

;; Priority level boundaries
(define-constant min-priority u1)
(define-constant max-priority u10)
(define-constant default-priority u5)

;; System limits
(define-constant max-contacts-per-user u50)
(define-constant max-pattern-length u100)
(define-constant cooldown-period u144) ;; ~24 hours in blocks (10 min blocks)

;; Priority thresholds
(define-constant critical-priority u8)
(define-constant high-priority u6)
(define-constant medium-priority u4)

;; Data Variables
(define-data-var total-overrides uint u0)
(define-data-var global-emergency-mode bool false)

;; Data Maps

;; Stores emergency contact allowlist for each user
(define-map emergency-contacts
  { user: principal, contact: principal }
  {
    priority: uint,
    added-at: uint,
    last-override: uint,
    override-count: uint,
    is-active: bool,
    nickname: (string-ascii 50)
  }
)

;; Tracks contact count per user
(define-map user-contact-counts
  principal
  { total-contacts: uint, active-contacts: uint }
)

;; Stores override patterns for pattern-based matching
(define-map override-patterns
  { user: principal, pattern-id: uint }
  {
    pattern-type: (string-ascii 20),
    pattern-value: (string-ascii 100),
    priority: uint,
    match-count: uint,
    created-at: uint,
    is-active: bool
  }
)

;; Tracks pattern count per user
(define-map user-pattern-counts
  principal
  uint
)

;; Stores override history for audit trail
(define-map override-history
  { user: principal, override-id: uint }
  {
    sender: principal,
    timestamp: uint,
    priority-level: uint,
    was-allowed: bool,
    reason: (string-ascii 50)
  }
)

;; User settings and preferences
(define-map user-settings
  principal
  {
    override-enabled: bool,
    minimum-priority-threshold: uint,
    cooldown-enabled: bool,
    auto-block-low-priority: bool,
    total-overrides: uint,
    last-updated: uint
  }
)

;; Contact groups for batch management
(define-map contact-groups
  { user: principal, group-name: (string-ascii 30) }
  {
    group-priority: uint,
    member-count: uint,
    created-at: uint,
    is-active: bool
  }
)

;; Temporary override blocks (cooldown)
(define-map override-cooldowns
  { user: principal, contact: principal }
  { blocked-until: uint, reason: (string-ascii 50) }
)

;; Private Functions

;; Check if contact is in cooldown period
(define-private (is-in-cooldown (user principal) (contact principal))
  (match (map-get? override-cooldowns { user: user, contact: contact })
    cooldown (< stacks-block-height (get blocked-until cooldown))
    false
  )
)

;; Validate priority level is within bounds
(define-private (is-valid-priority (priority uint))
  (and (>= priority min-priority) (<= priority max-priority))
)

;; Get user's minimum priority threshold
(define-private (get-min-threshold (user principal))
  (match (map-get? user-settings user)
    settings (get minimum-priority-threshold settings)
    default-priority
  )
)

;; Check if priority meets user's threshold
(define-private (meets-threshold (user principal) (priority uint))
  (>= priority (get-min-threshold user))
)

;; Increment override counter
(define-private (increment-override-count (user principal) (contact principal))
  (match (map-get? emergency-contacts { user: user, contact: contact })
    contact-data
      (begin
        (map-set emergency-contacts
          { user: user, contact: contact }
          (merge contact-data {
            override-count: (+ (get override-count contact-data) u1),
            last-override: stacks-block-height
          })
        )
        (ok true)
      )
    (ok false)
  )
)

;; Record override attempt in history
(define-private (record-override (user principal) (sender principal) (priority uint) (allowed bool))
  (let
    (
      (settings (unwrap-panic (map-get? user-settings user)))
      (override-id (get total-overrides settings))
    )
    (map-set override-history
      { user: user, override-id: override-id }
      {
        sender: sender,
        timestamp: stacks-block-height,
        priority-level: priority,
        was-allowed: allowed,
        reason: "automatic-check"
      }
    )
    (map-set user-settings user
      (merge settings { total-overrides: (+ override-id u1) })
    )
    (ok true)
  )
)

;; Public Functions

;; Initialize user settings with defaults
(define-public (initialize-user)
  (let
    ((existing-settings (map-get? user-settings tx-sender)))
    (if (is-none existing-settings)
      (begin
        (map-set user-settings tx-sender {
          override-enabled: true,
          minimum-priority-threshold: default-priority,
          cooldown-enabled: false,
          auto-block-low-priority: false,
          total-overrides: u0,
          last-updated: stacks-block-height
        })
        (map-set user-contact-counts tx-sender {
          total-contacts: u0,
          active-contacts: u0
        })
        (map-set user-pattern-counts tx-sender u0)
        (ok true)
      )
      (ok false)
    )
  )
)

;; Add emergency contact to allowlist
(define-public (add-emergency-contact (contact principal) (priority uint) (nickname (string-ascii 50)))
  (let
    (
      (contact-counts (unwrap! (map-get? user-contact-counts tx-sender) err-user-not-initialized))
      (existing-contact (map-get? emergency-contacts { user: tx-sender, contact: contact }))
    )
    ;; Validate inputs
    (asserts! (is-valid-priority priority) err-invalid-priority)
    (asserts! (is-none existing-contact) err-contact-already-exists)
    (asserts! (< (get total-contacts contact-counts) max-contacts-per-user) err-max-contacts-reached)
    
    ;; Add contact
    (map-set emergency-contacts
      { user: tx-sender, contact: contact }
      {
        priority: priority,
        added-at: stacks-block-height,
        last-override: u0,
        override-count: u0,
        is-active: true,
        nickname: nickname
      }
    )
    
    ;; Update contact counts
    (map-set user-contact-counts tx-sender
      {
        total-contacts: (+ (get total-contacts contact-counts) u1),
        active-contacts: (+ (get active-contacts contact-counts) u1)
      }
    )
    
    (ok true)
  )
)

;; Remove emergency contact from allowlist
(define-public (remove-emergency-contact (contact principal))
  (let
    (
      (existing-contact (unwrap! (map-get? emergency-contacts { user: tx-sender, contact: contact }) err-contact-not-found))
      (contact-counts (unwrap! (map-get? user-contact-counts tx-sender) err-user-not-initialized))
    )
    ;; Deactivate contact
    (map-set emergency-contacts
      { user: tx-sender, contact: contact }
      (merge existing-contact { is-active: false })
    )
    
    ;; Update counts
    (map-set user-contact-counts tx-sender
      (merge contact-counts {
        active-contacts: (- (get active-contacts contact-counts) u1)
      })
    )
    
    (ok true)
  )
)

;; Update priority level for existing contact
(define-public (set-priority-level (contact principal) (new-priority uint))
  (let
    (
      (existing-contact (unwrap! (map-get? emergency-contacts { user: tx-sender, contact: contact }) err-contact-not-found))
    )
    (asserts! (is-valid-priority new-priority) err-invalid-priority)
    
    (map-set emergency-contacts
      { user: tx-sender, contact: contact }
      (merge existing-contact { priority: new-priority })
    )
    
    (ok true)
  )
)

;; Check if sender is allowed to override and send notification
(define-public (check-override-allowed (user principal) (sender principal))
  (let
    (
      (settings (unwrap! (map-get? user-settings user) err-user-not-initialized))
      (contact-data (map-get? emergency-contacts { user: user, contact: sender }))
    )
    ;; Check if overrides are enabled
    (asserts! (get override-enabled settings) err-override-denied)
    
    (match contact-data
      contact
        (begin
          ;; Check if contact is active
          (asserts! (get is-active contact) err-override-denied)
          
          ;; Check cooldown if enabled
          (if (get cooldown-enabled settings)
            (asserts! (not (is-in-cooldown user sender)) err-cooldown-active)
            true
          )
          
          ;; Check if priority meets threshold
          (asserts! (meets-threshold user (get priority contact)) err-override-denied)
          
          ;; Record override and increment counters
          (unwrap! (increment-override-count user sender) err-override-denied)
          (unwrap! (record-override user sender (get priority contact) true) err-override-denied)
          
          (ok true)
        )
      ;; Contact not in allowlist
      (begin
        (unwrap! (record-override user sender u0 false) err-override-denied)
        err-override-denied
      )
    )
  )
)

;; Update user settings
(define-public (update-settings (override-enabled bool) (min-threshold uint) (cooldown-enabled bool))
  (let
    (
      (current-settings (unwrap! (map-get? user-settings tx-sender) err-user-not-initialized))
    )
    (asserts! (is-valid-priority min-threshold) err-invalid-priority)
    
    (map-set user-settings tx-sender
      (merge current-settings {
        override-enabled: override-enabled,
        minimum-priority-threshold: min-threshold,
        cooldown-enabled: cooldown-enabled,
        last-updated: stacks-block-height
      })
    )
    
    (ok true)
  )
)

;; Add override pattern for pattern-based matching
(define-public (add-override-pattern (pattern-type (string-ascii 20)) (pattern-value (string-ascii 100)) (priority uint))
  (let
    (
      (pattern-count (unwrap! (map-get? user-pattern-counts tx-sender) err-user-not-initialized))
      (pattern-id (+ pattern-count u1))
    )
    (asserts! (is-valid-priority priority) err-invalid-priority)
    
    (map-set override-patterns
      { user: tx-sender, pattern-id: pattern-id }
      {
        pattern-type: pattern-type,
        pattern-value: pattern-value,
        priority: priority,
        match-count: u0,
        created-at: stacks-block-height,
        is-active: true
      }
    )
    
    (map-set user-pattern-counts tx-sender pattern-id)
    
    (ok pattern-id)
  )
)

;; Activate cooldown for specific contact
(define-public (activate-cooldown (contact principal) (duration uint) (reason (string-ascii 50)))
  (let
    (
      (existing-contact (unwrap! (map-get? emergency-contacts { user: tx-sender, contact: contact }) err-contact-not-found))
      (blocked-until (+ stacks-block-height duration))
    )
    (map-set override-cooldowns
      { user: tx-sender, contact: contact }
      { blocked-until: blocked-until, reason: reason }
    )
    
    (ok true)
  )
)

;; Create contact group for batch management
(define-public (create-contact-group (group-name (string-ascii 30)) (group-priority uint))
  (let
    (
      (existing-group (map-get? contact-groups { user: tx-sender, group-name: group-name }))
    )
    (asserts! (is-none existing-group) err-contact-already-exists)
    (asserts! (is-valid-priority group-priority) err-invalid-priority)
    
    (map-set contact-groups
      { user: tx-sender, group-name: group-name }
      {
        group-priority: group-priority,
        member-count: u0,
        created-at: stacks-block-height,
        is-active: true
      }
    )
    
    (ok true)
  )
)

;; Read-Only Functions

;; Get emergency contact details
(define-read-only (get-emergency-contact (user principal) (contact principal))
  (ok (map-get? emergency-contacts { user: user, contact: contact }))
)

;; Get all contact counts for user
(define-read-only (get-contact-counts (user principal))
  (ok (map-get? user-contact-counts user))
)

;; Get user settings
(define-read-only (get-user-settings (user principal))
  (ok (map-get? user-settings user))
)

;; Check if contact is active
(define-read-only (is-contact-active (user principal) (contact principal))
  (match (map-get? emergency-contacts { user: user, contact: contact })
    contact-data (ok (get is-active contact-data))
    (ok false)
  )
)

;; Get contact priority
(define-read-only (get-contact-priority (user principal) (contact principal))
  (match (map-get? emergency-contacts { user: user, contact: contact })
    contact-data (ok (get priority contact-data))
    err-contact-not-found
  )
)

;; Get override history entry
(define-read-only (get-override-history (user principal) (override-id uint))
  (ok (map-get? override-history { user: user, override-id: override-id }))
)

;; Get pattern details
(define-read-only (get-pattern (user principal) (pattern-id uint))
  (ok (map-get? override-patterns { user: user, pattern-id: pattern-id }))
)

;; Check if cooldown is active for contact
(define-read-only (check-cooldown-status (user principal) (contact principal))
  (ok (is-in-cooldown user contact))
)

;; Get contact group details
(define-read-only (get-contact-group (user principal) (group-name (string-ascii 30)))
  (ok (map-get? contact-groups { user: user, group-name: group-name }))
)

;; Get total number of patterns for user
(define-read-only (get-pattern-count (user principal))
  (ok (map-get? user-pattern-counts user))
)


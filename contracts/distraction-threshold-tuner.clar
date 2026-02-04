;; title: distraction-threshold-tuner
;; version: 1.0.0
;; summary: Learns ideal focus duration and adjusts block times based on user behavior
;; description: Manages focus sessions with adaptive threshold tuning for optimal productivity

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-not-authorized (err u100))
(define-constant err-invalid-session (err u101))
(define-constant err-session-not-found (err u102))
(define-constant err-session-already-active (err u103))
(define-constant err-invalid-threshold (err u104))
(define-constant err-invalid-rating (err u105))
(define-constant err-user-not-initialized (err u106))
(define-constant err-invalid-duration (err u107))
(define-constant err-session-not-active (err u108))

;; Threshold boundaries
(define-constant min-threshold u1)
(define-constant max-threshold u10)
(define-constant min-duration u900) ;; 15 minutes in seconds
(define-constant max-duration u14400) ;; 4 hours in seconds
(define-constant default-threshold u5)
(define-constant default-duration u3600) ;; 1 hour default

;; Session status constants
(define-constant status-active "active")
(define-constant status-completed "completed")
(define-constant status-interrupted "interrupted")

;; Data Variables
(define-data-var session-nonce uint u0)

;; Data Maps

;; Stores user threshold profiles and learning data
(define-map user-thresholds
  principal
  {
    current-threshold: uint,
    optimal-duration: uint,
    total-sessions: uint,
    successful-sessions: uint,
    average-completion-rate: uint,
    last-updated: uint,
    total-focus-time: uint
  }
)

;; Stores individual focus session records
(define-map focus-sessions
  { user: principal, session-id: uint }
  {
    start-time: uint,
    end-time: uint,
    planned-duration: uint,
    actual-duration: uint,
    threshold-level: uint,
    status: (string-ascii 20),
    completion-rating: uint,
    interruption-count: uint
  }
)

;; Tracks active sessions per user
(define-map active-sessions
  principal
  { session-id: uint, is-active: bool }
)

;; Stores historical threshold adjustments
(define-map threshold-history
  { user: principal, adjustment-id: uint }
  {
    old-threshold: uint,
    new-threshold: uint,
    timestamp: uint,
    reason: (string-ascii 50)
  }
)

;; Tracks user statistics for analytics
(define-map user-statistics
  principal
  {
    longest-session: uint,
    total-interruptions: uint,
    best-time-of-day: uint,
    streak-count: uint,
    last-session-date: uint
  }
)

;; Private Functions

;; Calculate completion rate percentage
(define-private (calculate-completion-rate (successful uint) (total uint))
  (if (is-eq total u0)
    u0
    (/ (* successful u100) total)
  )
)

;; Determine optimal duration based on historical performance
(define-private (calculate-optimal-duration (threshold uint) (completion-rate uint))
  (if (>= completion-rate u80)
    ;; High success rate: increase duration
    (if (<= threshold u3)
      u2700  ;; 45 min for high sensitivity
      (if (<= threshold u6)
        u5400  ;; 90 min for medium
        u7200  ;; 2 hours for low sensitivity
      )
    )
    ;; Lower success rate: decrease duration
    (if (<= threshold u3)
      u1800  ;; 30 min
      (if (<= threshold u6)
        u3600  ;; 60 min
        u5400  ;; 90 min
      )
    )
  )
)

;; Update user statistics based on session completion
(define-private (update-statistics (user principal) (duration uint) (interruptions uint))
  (let
    (
      (current-stats (default-to
        { longest-session: u0, total-interruptions: u0, best-time-of-day: u0, streak-count: u0, last-session-date: u0 }
        (map-get? user-statistics user)
      ))
      (new-longest (if (> duration (get longest-session current-stats)) duration (get longest-session current-stats)))
    )
    (map-set user-statistics user
      (merge current-stats {
        longest-session: new-longest,
        total-interruptions: (+ (get total-interruptions current-stats) interruptions),
        last-session-date: stacks-block-height
      })
    )
    (ok true)
  )
)

;; Public Functions

;; Initialize user profile with default values
(define-public (initialize-user)
  (let
    ((existing-profile (map-get? user-thresholds tx-sender)))
    (if (is-none existing-profile)
      (begin
        (map-set user-thresholds tx-sender {
          current-threshold: default-threshold,
          optimal-duration: default-duration,
          total-sessions: u0,
          successful-sessions: u0,
          average-completion-rate: u0,
          last-updated: stacks-block-height,
          total-focus-time: u0
        })
        (map-set user-statistics tx-sender {
          longest-session: u0,
          total-interruptions: u0,
          best-time-of-day: u0,
          streak-count: u0,
          last-session-date: u0
        })
        (ok true)
      )
      (ok false)
    )
  )
)

;; Start a new focus session
(define-public (start-focus-session (duration uint) (threshold uint))
  (let
    (
      (user-profile (unwrap! (map-get? user-thresholds tx-sender) err-user-not-initialized))
      (active-session (map-get? active-sessions tx-sender))
      (session-id (+ (var-get session-nonce) u1))
    )
    ;; Validate inputs
    (asserts! (and (>= duration min-duration) (<= duration max-duration)) err-invalid-duration)
    (asserts! (and (>= threshold min-threshold) (<= threshold max-threshold)) err-invalid-threshold)
    ;; Check no active session
    (asserts! (or (is-none active-session) (not (get is-active (unwrap-panic active-session)))) err-session-already-active)
    
    ;; Create new session
    (map-set focus-sessions
      { user: tx-sender, session-id: session-id }
      {
        start-time: stacks-block-height,
        end-time: u0,
        planned-duration: duration,
        actual-duration: u0,
        threshold-level: threshold,
        status: status-active,
        completion-rating: u0,
        interruption-count: u0
      }
    )
    
    ;; Mark session as active
    (map-set active-sessions tx-sender { session-id: session-id, is-active: true })
    
    ;; Increment session nonce
    (var-set session-nonce session-id)
    
    (ok session-id)
  )
)

;; End current focus session with rating
(define-public (end-focus-session (session-id uint) (rating uint) (interruption-count uint))
  (let
    (
      (active-session (unwrap! (map-get? active-sessions tx-sender) err-session-not-found))
      (session (unwrap! (map-get? focus-sessions { user: tx-sender, session-id: session-id }) err-session-not-found))
      (user-profile (unwrap! (map-get? user-thresholds tx-sender) err-user-not-initialized))
      (actual-duration (- stacks-block-height (get start-time session)))
      (is-successful (>= rating u7)) ;; Rating 7+ considered successful
      (new-total-sessions (+ (get total-sessions user-profile) u1))
      (new-successful (if is-successful (+ (get successful-sessions user-profile) u1) (get successful-sessions user-profile)))
      (new-completion-rate (calculate-completion-rate new-successful new-total-sessions))
      (new-optimal-duration (calculate-optimal-duration (get threshold-level session) new-completion-rate))
    )
    ;; Validate session and rating
    (asserts! (get is-active active-session) err-session-not-active)
    (asserts! (is-eq (get session-id active-session) session-id) err-invalid-session)
    (asserts! (and (>= rating u1) (<= rating u10)) err-invalid-rating)
    
    ;; Update session record
    (map-set focus-sessions
      { user: tx-sender, session-id: session-id }
      (merge session {
        end-time: stacks-block-height,
        actual-duration: actual-duration,
        status: status-completed,
        completion-rating: rating,
        interruption-count: interruption-count
      })
    )
    
    ;; Update user profile with learning data
    (map-set user-thresholds tx-sender
      (merge user-profile {
        total-sessions: new-total-sessions,
        successful-sessions: new-successful,
        average-completion-rate: new-completion-rate,
        optimal-duration: new-optimal-duration,
        last-updated: stacks-block-height,
        total-focus-time: (+ (get total-focus-time user-profile) actual-duration)
      })
    )
    
    ;; Deactivate session
    (map-set active-sessions tx-sender { session-id: session-id, is-active: false })
    
    ;; Update statistics
    (unwrap! (update-statistics tx-sender actual-duration interruption-count) err-invalid-session)
    
    (ok true)
  )
)

;; Manually adjust distraction threshold
(define-public (adjust-threshold (new-threshold uint) (reason (string-ascii 50)))
  (let
    (
      (user-profile (unwrap! (map-get? user-thresholds tx-sender) err-user-not-initialized))
      (old-threshold (get current-threshold user-profile))
      (adjustment-id (get total-sessions user-profile))
    )
    ;; Validate threshold
    (asserts! (and (>= new-threshold min-threshold) (<= new-threshold max-threshold)) err-invalid-threshold)
    
    ;; Update threshold
    (map-set user-thresholds tx-sender
      (merge user-profile {
        current-threshold: new-threshold,
        last-updated: stacks-block-height
      })
    )
    
    ;; Record adjustment history
    (map-set threshold-history
      { user: tx-sender, adjustment-id: adjustment-id }
      {
        old-threshold: old-threshold,
        new-threshold: new-threshold,
        timestamp: stacks-block-height,
        reason: reason
      }
    )
    
    (ok true)
  )
)

;; Report interruption during active session
(define-public (report-interruption (session-id uint))
  (let
    (
      (active-session (unwrap! (map-get? active-sessions tx-sender) err-session-not-found))
      (session (unwrap! (map-get? focus-sessions { user: tx-sender, session-id: session-id }) err-session-not-found))
    )
    (asserts! (get is-active active-session) err-session-not-active)
    (asserts! (is-eq (get session-id active-session) session-id) err-invalid-session)
    
    ;; Increment interruption count
    (map-set focus-sessions
      { user: tx-sender, session-id: session-id }
      (merge session {
        interruption-count: (+ (get interruption-count session) u1)
      })
    )
    
    (ok true)
  )
)

;; Read-Only Functions

;; Get user threshold profile
(define-read-only (get-user-profile (user principal))
  (ok (map-get? user-thresholds user))
)

;; Get optimal duration recommendation
(define-read-only (get-optimal-duration (user principal))
  (match (map-get? user-thresholds user)
    profile (ok (get optimal-duration profile))
    err-user-not-initialized
  )
)

;; Get session details
(define-read-only (get-session (user principal) (session-id uint))
  (ok (map-get? focus-sessions { user: user, session-id: session-id }))
)

;; Get active session for user
(define-read-only (get-active-session (user principal))
  (ok (map-get? active-sessions user))
)

;; Get user statistics
(define-read-only (get-user-statistics (user principal))
  (ok (map-get? user-statistics user))
)

;; Get completion rate for user
(define-read-only (get-completion-rate (user principal))
  (match (map-get? user-thresholds user)
    profile (ok (get average-completion-rate profile))
    err-user-not-initialized
  )
)

;; Check if user has active session
(define-read-only (has-active-session (user principal))
  (match (map-get? active-sessions user)
    session (ok (get is-active session))
    (ok false)
  )
)


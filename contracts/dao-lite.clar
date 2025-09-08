;; DAO-lite Treasury — Main Contract
;; Features:
;; - Member registry (members can vote on proposals)
;; - Admin multisig (owners, threshold, whitelist, membership, pause)
;; - Text proposals and Treasury transfer proposals (STX or SIP-010)
;; - Recipient whitelist; emergency pause; block-height deadlines

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Constants & Errors
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-constant ERR-ALREADY-INIT u1)
(define-constant ERR-NOT-OWNER u2)
(define-constant ERR-ALREADY-CONFIRMED u3)
(define-constant ERR-NOT-BOOTSTRAPPED u4)
(define-constant ERR-INSUFFICIENT-SIGS u5)
(define-constant ERR-NOT-MEMBER u6)
(define-constant ERR-PROPOSAL-CLOSED u7)
(define-constant ERR-ALREADY-VOTED u8)
(define-constant ERR-NOT-FOUND u9)
(define-constant ERR-NOT-WHITELISTED u10)
(define-constant ERR-PAUSED u11)
(define-constant ERR-EXECUTED u12)
(define-constant ERR-TRANSFER-FAILED u13)
(define-constant ERR-DEADLINE-TOO-SOON u14)
(define-constant ERR-NOT-PAST-DEADLINE u15)

(define-constant ERR-BAD-THRESHOLD u1000)
(define-constant ERR-BAD-PASS-PCT u1001)
(define-constant ERR-PASS-PCT-OUT-OF-RANGE u1002)
(define-constant ERR-MIN-DUR-TOO-SMALL u1003)

(define-constant TAG-SET-PAUSED u1)
(define-constant TAG-ADD-OWNER u2)
(define-constant TAG-REMOVE-OWNER u3)
(define-constant TAG-SET-THRESHOLD u4)
(define-constant TAG-ADD-MEMBER u5)
(define-constant TAG-REMOVE-MEMBER u6)
(define-constant TAG-ADD-WHITELIST u7)
(define-constant TAG-REMOVE-WHITELIST u8)

(define-constant KIND-TEXT u1)
(define-constant KIND-TRANSFER-STX u2)
(define-constant KIND-TRANSFER-SIP10 u3)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Config params (set during bootstrap)
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-data-var quorum-min uint u1)
(define-data-var pass-pct uint u51)
(define-data-var min-duration uint u20)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Global state
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-data-var is-bootstrapped bool false)
(define-data-var paused bool false)

(define-data-var admin-threshold uint u0)
(define-data-var admin-owners-count uint u0)
(define-map admin-owners { owner: principal } { active: bool })

(define-data-var admin-action-last-id uint u0)
(define-map admin-actions { id: uint }
  { tag: uint, p1: (optional principal), u1: (optional uint), b1: (optional bool), executed: bool })
(define-map admin-action-confirms { id: uint, owner: principal } { ok: bool })
(define-map admin-action-counts { id: uint } { count: uint })

(define-map members { who: principal } { active: bool })
(define-map whitelist { who: principal } { active: bool })

(define-data-var proposal-last-id uint u0)
(define-map proposals { id: uint }
  { proposer: principal, description: (string-utf8 256), kind: uint, token: (optional principal),
    amount: (optional uint), recipient: (optional principal), created-at: uint, deadline: uint,
    yes: uint, no: uint, executed: bool, canceled: bool })
(define-map has-voted { id: uint, voter: principal } { ok: bool })

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Utilities
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-read-only (is-owner (p principal)) (is-some (map-get? admin-owners { owner: p })))
(define-read-only (is-member (p principal)) (is-some (map-get? members { who: p })))
(define-read-only (is-whitelisted (p principal)) (is-some (map-get? whitelist { who: p })))

(define-read-only (proposal-open? (id uint))
  (let ((x (map-get? proposals { id: id })))
    (match x p
      (and (not (get executed p)) (not (get canceled p)) (< block-height (get deadline p)))
      false)))

(define-read-only (proposal-passed? (id uint))
  (let ((x (map-get? proposals { id: id })))
    (match x p
      (let ((yes (get yes p)) (no (get no p)))
        (let ((total (+ yes no)))
          (and (>= total (var-get quorum-min))
               (>= (* yes u100) (* (var-get pass-pct) total)))))
      false)))

(define-private (ensure-bootstrapped) (asserts! (var-get is-bootstrapped) (err ERR-NOT-BOOTSTRAPPED)))
(define-private (ensure-owner) (asserts! (is-owner tx-sender) (err ERR-NOT-OWNER)))
(define-private (ensure-member) (asserts! (is-member tx-sender) (err ERR-NOT-MEMBER)))
(define-private (ensure-unpaused) (asserts! (not (var-get paused)) (err ERR-PAUSED)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Bootstrap (call once right after deployment)
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-public (bootstrap (owners (list 15 principal)) (threshold uint)
                          (quorum uint) (pass-percent uint) (min-dur uint))
  (begin
    (asserts! (not (var-get is-bootstrapped)) (err ERR-ALREADY-INIT))
    (asserts! (>= threshold u1) (err ERR-BAD-THRESHOLD))
    (asserts! (>= pass-percent u1) (err ERR-BAD-PASS-PCT))
    (asserts! (<= pass-percent u100) (err ERR-PASS-PCT-OUT-OF-RANGE))
    (asserts! (>= min-dur u5) (err ERR-MIN-DUR-TOO-SMALL))
    (let ((count (fold add-owner owners u0)))
      (var-set admin-owners-count count)
      (var-set admin-threshold threshold)
      (var-set quorum-min quorum)
      (var-set pass-pct pass-percent)
      (var-set min-duration min-dur)
      (var-set is-bootstrapped true)
      (ok count))))

(define-private (add-owner (o principal) (acc uint))
  (begin (map-set admin-owners { owner: o } { active: true }) (+ acc u1)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Admin Multisig: propose → confirm → execute
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-public (msig-propose-set-paused (p bool))
  (begin (ensure-bootstrapped) (ensure-owner)
    (let ((id (+ (var-get admin-action-last-id) u1)))
      (var-set admin-action-last-id id)
      (map-set admin-actions { id: id }
        { tag: TAG-SET-PAUSED, p1: none, u1: none, b1: (some p), executed: false })
      (map-set admin-action-confirms { id: id, owner: tx-sender } { ok: true })
      (map-set admin-action-counts { id: id } { count: u1 })
      (ok id))))

(define-public (msig-propose-add-owner (o principal))
  (begin (ensure-bootstrapped) (ensure-owner)
    (let ((id (+ (var-get admin-action-last-id) u1)))
      (var-set admin-action-last-id id)
      (map-set admin-actions { id: id }
        { tag: TAG-ADD-OWNER, p1: (some o), u1: none, b1: none, executed: false })
      (map-set admin-action-confirms { id: id, owner: tx-sender } { ok: true })
      (map-set admin-action-counts { id: id } { count: u1 })
      (ok id))))

(define-public (msig-propose-remove-owner (o principal))
  (begin (ensure-bootstrapped) (ensure-owner)
    (let ((id (+ (var-get admin-action-last-id) u1)))
      (var-set admin-action-last-id id)
      (map-set admin-actions { id: id }
        { tag: TAG-REMOVE-OWNER, p1: (some o), u1: none, b1: none, executed: false })
      (map-set admin-action-confirms { id: id, owner: tx-sender } { ok: true })
      (map-set admin-action-counts { id: id } { count: u1 })
      (ok id))))

(define-public (msig-propose-set-threshold (t uint))
  (begin (ensure-bootstrapped) (ensure-owner)
    (let ((id (+ (var-get admin-action-last-id) u1)))
      (var-set admin-action-last-id id)
      (map-set admin-actions { id: id }
        { tag: TAG-SET-THRESHOLD, p1: none, u1: (some t), b1: none, executed: false })
      (map-set admin-action-confirms { id: id, owner: tx-sender } { ok: true })
      (map-set admin-action-counts { id: id } { count: u1 })
      (ok id))))

(define-public (msig-propose-add-member (m principal))
  (begin (ensure-bootstrapped) (ensure-owner)
    (let ((id (+ (var-get admin-action-last-id) u1)))
      (var-set admin-action-last-id id)
      (map-set admin-actions { id: id }
        { tag: TAG-ADD-MEMBER, p1: (some m), u1: none, b1: none, executed: false })
      (map-set admin-action-confirms { id: id, owner: tx-sender } { ok: true })
      (map-set admin-action-counts { id: id } { count: u1 })
      (ok id))))

(define-public (msig-propose-remove-member (m principal))
  (begin (ensure-bootstrapped) (ensure-owner)
    (let ((id (+ (var-get admin-action-last-id) u1)))
      (var-set admin-action-last-id id)
      (map-set admin-actions { id: id }
        { tag: TAG-REMOVE-MEMBER, p1: (some m), u1: none, b1: none, executed: false })
      (map-set admin-action-confirms { id: id, owner: tx-sender } { ok: true })
      (map-set admin-action-counts { id: id } { count: u1 })
      (ok id))))

(define-public (msig-propose-add-whitelist (w principal))
  (begin (ensure-bootstrapped) (ensure-owner)
    (let ((id (+ (var-get admin-action-last-id) u1)))
      (var-set admin-action-last-id id)
      (map-set admin-actions { id: id }
        { tag: TAG-ADD-WHITELIST, p1: (some w), u1: none, b1: none, executed: false })
      (map-set admin-action-confirms { id: id, owner: tx-sender } { ok: true })
      (map-set admin-action-counts { id: id } { count: u1 })
      (ok id))))

(define-public (msig-propose-remove-whitelist (w principal))
  (begin (ensure-bootstrapped) (ensure-owner)
    (let ((id (+ (var-get admin-action-last-id) u1)))
      (var-set admin-action-last-id id)
      (map-set admin-actions { id: id }
        { tag: TAG-REMOVE-WHITELIST, p1: (some w), u1: none, b1: none, executed: false })
      (map-set admin-action-confirms { id: id, owner: tx-sender } { ok: true })
      (map-set admin-action-counts { id: id } { count: u1 })
      (ok id))))

(define-public (msig-confirm (id uint))
  (begin (ensure-bootstrapped) (ensure-owner)
    (asserts! (is-some (map-get? admin-actions { id: id })) (err ERR-NOT-FOUND))
    (asserts! (is-none (map-get? admin-action-confirms { id: id, owner: tx-sender })) (err ERR-ALREADY-CONFIRMED))
    (let ((c (default-to u0 (get count (map-get? admin-action-counts { id: id })))))
      (map-set admin-action-confirms { id: id, owner: tx-sender } { ok: true })
      (map-set admin-action-counts { id: id } { count: (+ c u1) })
      (ok (+ c u1)))))

(define-public (msig-execute (id uint))
  (begin (ensure-bootstrapped) (ensure-owner)
    (let ((a? (map-get? admin-actions { id: id })))
      (match a? a
        (begin
          (asserts! (not (get executed a)) (err ERR-EXECUTED))
          (let ((count (default-to u0 (get count (map-get? admin-action-counts { id: id })))))
            (asserts! (>= count (var-get admin-threshold)) (err ERR-INSUFFICIENT-SIGS))
            (match (get tag a)
              TAG-SET-PAUSED (begin
                (var-set paused (default-to false (get b1 a)))
                (map-set admin-actions { id: id } (merge a { executed: true })) (ok true))
              TAG-ADD-OWNER (begin
                (map-set admin-owners { owner: (unwrap-panic (get p1 a)) } { active: true })
                (var-set admin-owners-count (+ (var-get admin-owners-count) u1))
                (map-set admin-actions { id: id } (merge a { executed: true })) (ok true))
              TAG-REMOVE-OWNER (begin
                (map-delete admin-owners { owner: (unwrap-panic (get p1 a)) })
                (var-set admin-owners-count (- (var-get admin-owners-count) u1))
                (map-set admin-actions { id: id } (merge a { executed: true })) (ok true))
              TAG-SET-THRESHOLD (begin
                (var-set admin-threshold (unwrap-panic (get u1 a)))
                (map-set admin-actions { id: id } (merge a { executed: true })) (ok true))
              TAG-ADD-MEMBER (begin
                (map-set members { who: (unwrap-panic (get p1 a)) } { active: true })
                (map-set admin-actions { id: id } (merge a { executed: true })) (ok true))
              TAG-REMOVE-MEMBER (begin
                (map-delete members { who: (unwrap-panic (get p1 a)) })
                (map-set admin-actions { id: id } (merge a { executed: true })) (ok true))
              TAG-ADD-WHITELIST (begin
                (map-set whitelist { who: (unwrap-panic (get p1 a)) } { active: true })
                (map-set admin-actions { id: id } (merge a { executed: true })) (ok true))
              TAG-REMOVE-WHITELIST (begin
                (map-delete whitelist { who: (unwrap-panic (get p1 a)) })
                (map-set admin-actions { id: id } (merge a { executed: true })) (ok true))
              (err ERR-NOT-FOUND))))
        (err ERR-NOT-FOUND)))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Proposals: create, vote, execute
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-public (propose-text (description (string-utf8 256)) (duration uint))
  (begin (ensure-bootstrapped) (ensure-member)
    (asserts! (>= duration (var-get min-duration)) (err ERR-DEADLINE-TOO-SOON))
    (let ((id (+ (var-get proposal-last-id) u1)) (deadline (+ block-height duration)))
      (var-set proposal-last-id id)
      (map-set proposals { id: id }
        { proposer: tx-sender, description: description, kind: KIND-TEXT,
          token: none, amount: none, recipient: none, created-at: block-height,
          deadline: deadline, yes: u0, no: u0, executed: false, canceled: false })
      (ok id))))

(define-public (propose-transfer-stx (recipient principal) (amount uint)
                                     (description (string-utf8 256)) (duration uint))
  (begin (ensure-bootstrapped) (ensure-member)
    (asserts! (>= duration (var-get min-duration)) (err ERR-DEADLINE-TOO-SOON))
    (asserts! (is-whitelisted recipient) (err ERR-NOT-WHITELISTED))
    (let ((id (+ (var-get proposal-last-id) u1)) (deadline (+ block-height duration)))
      (var-set proposal-last-id id)
      (map-set proposals { id: id }
        { proposer: tx-sender, description: description, kind: KIND-TRANSFER-STX,
          token: none, amount: (some amount), recipient: (some recipient),
          created-at: block-height, deadline: deadline, yes: u0, no: u0,
          executed: false, canceled: false })
      (ok id))))

(define-public (propose-transfer-sip10 (token principal) (recipient principal) (amount uint)
                                       (description (string-utf8 256)) (duration uint))
  (begin (ensure-bootstrapped) (ensure-member)
    (asserts! (>= duration (var-get min-duration)) (err ERR-DEADLINE-TOO-SOON))
    (asserts! (is-whitelisted recipient) (err ERR-NOT-WHITELISTED))
    (let ((id (+ (var-get proposal-last-id) u1)) (deadline (+ block-height duration)))
      (var-set proposal-last-id id)
      (map-set proposals { id: id }
        { proposer: tx-sender, description: description, kind: KIND-TRANSFER-SIP10,
          token: (some token), amount: (some amount), recipient: (some recipient),
          created-at: block-height, deadline: deadline, yes: u0, no: u0,
          executed: false, canceled: false })
      (ok id))))

(define-public (vote (id uint) (support bool))
  (begin (ensure-bootstrapped) (ensure-member)
    (asserts! (proposal-open? id) (err ERR-PROPOSAL-CLOSED))
    (asserts! (is-none (map-get? has-voted { id: id, voter: tx-sender })) (err ERR-ALREADY-VOTED))
    (let ((p? (map-get? proposals { id: id })))
      (match p? p
        (begin
          (map-set has-voted { id: id, voter: tx-sender } { ok: true })
          (if support
            (map-set proposals { id: id } (merge p { yes: (+ (get yes p) u1) }))
            (map-set proposals { id: id } (merge p { no: (+ (get no p) u1) })))
          (ok true))
        (err ERR-NOT-FOUND)))))

(define-public (execute (id uint))
  (begin (ensure-bootstrapped) (ensure-unpaused)
    (let ((p? (map-get? proposals { id: id })))
      (match p? p
        (begin
          (asserts! (not (get executed p)) (err ERR-EXECUTED))
          (asserts! (>= block-height (get deadline p)) (err ERR-NOT-PAST-DEADLINE))
          (asserts! (proposal-passed? id) (err ERR-INSUFFICIENT-SIGS))
          (match (get kind p)
            KIND-TEXT (begin
              (map-set proposals { id: id } (merge p { executed: true })) (ok true))
            KIND-TRANSFER-STX (begin
              (let ((amt (unwrap-panic (get amount p)))
                    (rcp (unwrap-panic (get recipient p))))
                (as-contract (unwrap! (stx-transfer? amt tx-sender rcp) ERR-TRANSFER-FAILED))
                (map-set proposals { id: id } (merge p { executed: true })) (ok true)))
            KIND-TRANSFER-SIP10 (begin
              (let ((amt (unwrap-panic (get amount p)))
                    (rcp (unwrap-panic (get recipient p)))
                    (tok (unwrap-panic (get token p))))
                (as-contract (unwrap! (contract-call? tok transfer amt tx-sender rcp none) ERR-TRANSFER-FAILED))
                (map-set proposals { id: id } (merge p { executed: true })) (ok true)))
            (err ERR-NOT-FOUND)))
        (err ERR-NOT-FOUND)))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Views
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-read-only (get-proposal (id uint))
  (default-to { proposer: 'ST000000000000000000002AMW42H, description: "", kind: u0,
                token: none, amount: none, recipient: none, created-at: u0, deadline: u0,
                yes: u0, no: u0, executed: false, canceled: false }
              (map-get? proposals { id: id })))

(define-read-only (get-admin-action (id uint))
  (default-to { tag: u0, p1: none, u1: none, b1: none, executed: false }
              (map-get? admin-actions { id: id })))

(define-read-only (get-config)
  { paused: (var-get paused),
    admin-threshold: (var-get admin-threshold),
    owners: (var-get admin-owners-count),
    quorum: (var-get quorum-min),
    pass-pct: (var-get pass-pct),
    min-duration: (var-get min-duration) })

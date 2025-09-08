;; Minimal SIP-010 FT trait
(define-trait sip010-ft-standard
  (
    (transfer (uint principal principal (optional (buff 34))) (response bool uint))
  )
)

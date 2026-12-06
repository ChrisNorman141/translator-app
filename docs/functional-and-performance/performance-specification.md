# System performance overview

The MVP target is a displayed result within five minutes of a representative two-minute English WAV becoming ready on the production FTP source. Test on the target 4 GB NVIDIA Nano with deployed model binaries and weights. Include polling, queue wait, transcription, simplification and client refresh in the measured interval.

Record the board, JetPack, model versions, test recording duration, FTP poll interval, backlog, timestamps and peak memory. Use clock-synchronised measurements and record whether the run starts cold or warm. Capture failures and stage timings when available. The target still requires Nano evidence.

The two model workers share one inference slot. For capacity planning, measure the combined time each job holds that slot and compare the observed service rate with the arrival rate and queue growth. The PRD defines the single-recording turnaround target. Queue depth, concurrent-client throughput and resource headroom have no agreed acceptance thresholds.

See the [product requirements](../requirements/product-requirements-document.md) and [target acceptance checks](../system/system-architecture.md#server-acceptance-evidence).

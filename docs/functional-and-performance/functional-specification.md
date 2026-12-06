# System functional overview

Audio Translator takes English speech recordings from users and an external FTP producer, processes them on the Nano and presents readable results on Android and Windows. The table describes how the complete system behaves at its external boundaries.

| Workflow | Expected behaviour |
| --- | --- |
| Connect | The user enters the gateway origin and a provisioned token on Android or Windows. A successful connection opens the collection. |
| Upload | A signed-in user chooses a WAV. The gateway registers a private job owned by that account. The same account can see it on both clients. |
| Import from FTP | Ingestion polls independently of the app. It imports final WAV names and skips a shared filename already registered. The producer must expose the final name only after the file is complete. |
| Track progress | The collection shows queued, transcribing, simplifying, complete or failed. A failed refresh preserves the last loaded collection and offers retry. |
| Read and play | A completed detail shows the original transcript, a meaning-preserving plain-English rewrite and a legend for highlighted nouns, adjectives and adverbs. Eligible users can play the original WAV. |
| Delete | The owner can delete a private item. Any authenticated user can delete a shared item. The resulting records and managed WAV are removed. An eligible original still on FTP can import again as a new job. |

Exercise private upload, shared import, reconnection and deletion using two test accounts and known English audio. See the [verification plan](../verification-and-validation/verification-plan.md).

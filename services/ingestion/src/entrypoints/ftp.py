import ftplib
import logging
import os
import tempfile
from pathlib import Path

from common.operational_log import event
from common.store import AUDIO, database, log
from src.domain.recordings import register
from src.data_access.repository import ftp_filename_claimed


def poll():
    with ftplib.FTP(timeout=15, encoding="utf-8") as ftp:
        ftp.connect(os.environ["FTP_HOST"], int(os.getenv("FTP_PORT", "21")))
        ftp.login(os.getenv("FTP_USER", "anonymous"), os.getenv("FTP_PASSWORD", ""))
        ftp.cwd(os.getenv("FTP_DIRECTORY", "/"))
        for entry in ftp.nlst():
            filename = entry.rsplit("/", 1)[-1]
            if not filename.lower().endswith(".wav") or "\n" in entry or "\r" in entry:
                continue
            # Skip known filenames before downloading. The unique database
            # claim still handles races between the check and registration.
            if ftp_filename_claimed(filename):
                continue
            try:
                with tempfile.TemporaryDirectory(dir=AUDIO) as directory:
                    path = Path(directory) / "download.wav"
                    with path.open("wb") as output:
                        ftp.retrbinary(f"RETR {entry}", output.write)
                    register(path, filename, None)
            except (ftplib.error_perm, ValueError) as error:
                with database() as cursor:
                    log(cursor, "ingestion", f"FTP WAV skipped: {type(error).__name__}")
                event("ingestion", "ftp_wav_skipped", level=logging.WARNING, error=type(error).__name__)

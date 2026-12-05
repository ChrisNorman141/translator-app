import os

import uvicorn

if __name__ == "__main__":
    certificate = os.getenv("API_TLS_CERT")
    private_key = os.getenv("API_TLS_KEY")
    if bool(certificate) != bool(private_key):
        raise ValueError("Configure both API_TLS_CERT and API_TLS_KEY")
    uvicorn.run(
        "src.entrypoints.api:app", host="0.0.0.0", port=8000,
        ssl_certfile=certificate, ssl_keyfile=private_key,
    )

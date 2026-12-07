# SSL echo server example

This Open Dylan example listens on TCP port `4007` and echoes each line it receives over
TLS. The server loads `certificate.pem` and `key.pem` from its working directory. Use the
bundled pair only for local testing. Anyone with a copy of the example has its private key.

## Generate a test certificate and key

The following OpenSSL command generated the bundled pair. It can overwrite `certificate.pem`
and `key.pem` in the working directory. To keep the existing files, run it in an empty
directory. OpenSSL writes the private key without encryption and prompts for the subject
of a self-signed certificate valid for 5,000 days.

```sh
openssl req -x509 -sha256 -nodes -days 5000 -newkey rsa:2048 -keyout key.pem -out certificate.pem
```

## Inspect the certificate

Run the OpenSSL command-line tool from the directory containing the certificate. The command
prints certificate details, including the subject and validity dates.

```sh
openssl x509 -in certificate.pem -text -noout
```

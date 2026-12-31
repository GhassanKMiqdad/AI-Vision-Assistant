"""Outgoing mail for account recovery.

* OutboxMailer — writes RFC-5322 `.eml` files to a local directory. For development and
  automated tests: nothing leaves the machine. The UI must not claim an e-mail was sent
  to the user's inbox in this mode (capabilities report `outbox`).
* SMTPMailer — real delivery through a configured SMTP server (credentials from env).
"""

from __future__ import annotations

import asyncio
import smtplib
import uuid
from datetime import UTC, datetime
from email.message import EmailMessage
from pathlib import Path
from typing import Protocol

from ava_api.settings import Settings


class Mailer(Protocol):
    mode: str

    async def send(self, to: str, subject: str, body: str) -> None: ...


def _message(sender: str, to: str, subject: str, body: str) -> EmailMessage:
    msg = EmailMessage()
    msg["From"], msg["To"], msg["Subject"] = sender, to, subject
    msg["Date"] = datetime.now(UTC).strftime("%a, %d %b %Y %H:%M:%S +0000")
    msg.set_content(body, charset="utf-8")
    return msg


class OutboxMailer:
    mode = "outbox"

    def __init__(self, directory: Path, sender: str) -> None:
        self.directory = Path(directory)
        self.sender = sender

    async def send(self, to: str, subject: str, body: str) -> None:
        msg = _message(self.sender, to, subject, body)
        self.directory.mkdir(parents=True, exist_ok=True)
        name = f"{datetime.now(UTC):%Y%m%dT%H%M%S}-{uuid.uuid4().hex[:8]}.eml"
        await asyncio.to_thread((self.directory / name).write_bytes, bytes(msg))


class SMTPMailer:
    mode = "smtp"

    def __init__(self, settings: Settings) -> None:
        self.s = settings

    def _send(self, msg: EmailMessage) -> None:
        s = self.s
        with smtplib.SMTP(s.smtp_host or "", s.smtp_port, timeout=20) as smtp:
            if s.smtp_starttls:
                smtp.starttls()
            if s.smtp_username and s.smtp_password:
                smtp.login(s.smtp_username, s.smtp_password.get_secret_value())
            smtp.send_message(msg)

    async def send(self, to: str, subject: str, body: str) -> None:
        await asyncio.to_thread(self._send, _message(self.s.mail_from or "", to, subject, body))


def build_mailer(settings: Settings) -> Mailer | None:
    mode = settings.resolved_mail_delivery
    if mode == "smtp":
        return SMTPMailer(settings)
    if mode == "outbox":
        return OutboxMailer(settings.mail_outbox_dir, settings.mail_from or "no-reply@localhost")
    return None

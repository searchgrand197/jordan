from pathlib import Path

from reportlab.lib import colors
from reportlab.lib.enums import TA_CENTER
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle, getSampleStyleSheet
from reportlab.lib.units import mm
from reportlab.platypus import (
    HRFlowable,
    ListFlowable,
    ListItem,
    Paragraph,
    SimpleDocTemplate,
    Spacer,
    Table,
    TableStyle,
)


def main() -> None:
    out = Path(__file__).resolve().parents[1] / "Smartledger_VPS_Incident_Report.pdf"
    doc = SimpleDocTemplate(
        str(out),
        pagesize=A4,
        leftMargin=18 * mm,
        rightMargin=18 * mm,
        topMargin=16 * mm,
        bottomMargin=16 * mm,
    )

    styles = getSampleStyleSheet()
    styles.add(
        ParagraphStyle(
            name="CoverTitle",
            parent=styles["Title"],
            fontSize=20,
            spaceAfter=6,
            textColor=colors.HexColor("#111827"),
        )
    )
    styles.add(
        ParagraphStyle(
            name="CoverSub",
            parent=styles["Normal"],
            fontSize=10,
            textColor=colors.HexColor("#4B5563"),
            alignment=TA_CENTER,
            spaceAfter=4,
        )
    )
    styles.add(
        ParagraphStyle(
            name="H1Custom",
            parent=styles["Heading1"],
            fontSize=14,
            spaceBefore=14,
            spaceAfter=8,
            textColor=colors.HexColor("#111827"),
        )
    )
    styles.add(
        ParagraphStyle(
            name="H2Custom",
            parent=styles["Heading2"],
            fontSize=11.5,
            spaceBefore=10,
            spaceAfter=6,
            textColor=colors.HexColor("#1F2937"),
        )
    )
    styles.add(
        ParagraphStyle(
            name="BodyCustom",
            parent=styles["Normal"],
            fontSize=9.5,
            leading=13,
            textColor=colors.HexColor("#111827"),
            spaceAfter=4,
        )
    )
    styles.add(
        ParagraphStyle(
            name="BulletBody",
            parent=styles["Normal"],
            fontSize=9.5,
            leading=13,
            textColor=colors.HexColor("#111827"),
        )
    )
    styles.add(
        ParagraphStyle(
            name="Small",
            parent=styles["Normal"],
            fontSize=8.5,
            textColor=colors.HexColor("#6B7280"),
        )
    )

    story = []
    story.append(Paragraph("VPS / Smartledger Incident Report", styles["CoverTitle"]))
    story.append(
        Paragraph("Server: srv1582562 (Hostinger KVM 1, ~3.8 GB RAM)", styles["CoverSub"])
    )
    story.append(
        Paragraph(
            "App: Smartledger — /root/smartledger — https://smartledger.intvice.com",
            styles["CoverSub"],
        )
    )
    story.append(Paragraph("Date range: 1 Dec 2026 → 5 Dec 2026", styles["CoverSub"]))
    story.append(Spacer(1, 6))
    story.append(HRFlowable(width="100%", thickness=1, color=colors.HexColor("#D1D5DB")))
    story.append(Spacer(1, 8))

    story.append(Paragraph("Summary", styles["H1Custom"]))
    story.append(
        Paragraph(
            "Several separate problems stacked on one small VPS: a WhatsApp sender CPU loop, "
            "duplicate Smartledger processes, a private GitHub repo blocking deploys, nginx "
            "pointing at a missing socket, and too many apps each running 3 Gunicorn workers. "
            "Smartledger is healthy again, WhatsApp CPU is normal, and RAM pressure is much lower.",
            styles["BodyCustom"],
        )
    )

    story.append(Paragraph("Issues Found", styles["H1Custom"]))
    issues = [
        (
            "1. Hostinger CPU limitation",
            [
                "Hostinger showed “CPU limitation activated”.",
                "Main cause: node /root/smartledger/message-sender/server.js at ~65% CPU.",
                "Root cause: Baileys reconnect loop (including after error 405) kept restarting the client.",
                "Extra Node processes also fought over port 8787.",
            ],
        ),
        (
            "2. WhatsApp QR / connection problems",
            [
                "QR page stuck on “Starting WhatsApp browser…”.",
                "Old WhatsApp client version was rejected (405).",
                "Broken / raced npm install left incomplete node_modules.",
                "Multiple senders started at once → Port 8787 already in use.",
            ],
        ),
        (
            "3. Site 502 Bad Gateway",
            [
                "nginx proxies Smartledger to unix:/run/smartledger.sock.",
                "App was sometimes started on port 8000 instead of that socket.",
                "Result: nginx could not find /run/smartledger.sock.",
            ],
        ),
        (
            "4. Deploy / Git problems",
            [
                "VPS folder was not always a clean git checkout.",
                "Local db.sqlite3 had been tracked in git (risk of overwriting live DB).",
                "Repo later became private, so VPS git pull / raw downloads failed.",
            ],
        ),
        (
            "5. Extreme RAM usage",
            [
                "RAM reached ~94% used, with only ~6% available, and no swap at first.",
                "Many apps on one box, most with 3 Gunicorn workers.",
                "Smartledger itself had multiple leftover Gunicorn stacks (~675 MB instead of ~105 MB).",
                "Largest other consumer: maabhargav (~638 MB).",
            ],
        ),
    ]
    for title, bullets in issues:
        story.append(Paragraph(title, styles["H2Custom"]))
        items = [
            ListItem(Paragraph(b, styles["BulletBody"]), leftIndent=8) for b in bullets
        ]
        story.append(
            ListFlowable(
                items,
                bulletType="bullet",
                start="•",
                leftIndent=12,
                spaceBefore=0,
                spaceAfter=4,
            )
        )

    story.append(Paragraph("What Was Resolved", styles["H1Custom"]))
    resolved = [
        (
            "Smartledger / WhatsApp",
            [
                "Updated WhatsApp sender to use current WhatsApp Web revision.",
                "Stopped infinite reconnect spin on 405; capped reconnect attempts.",
                "Set WHATSAPP_AUTO_START=false so status polling does not spawn competing Node processes.",
                "Clean reinstall/restart of one WhatsApp sender.",
                "Result: WhatsApp connected; Node CPU ~1–2% (was ~65%).",
            ],
        ),
        (
            "Smartledger web app",
            [
                "Bound Gunicorn to /run/smartledger.sock (what nginx expects).",
                "Removed duplicate Smartledger Gunicorn processes; left 1 master + 1 worker.",
                "Result: site 200, app ~105 MB RAM.",
            ],
        ),
        (
            "Safe deploy practice",
            [
                "Stopped tracking DB/secrets in git (.gitignore; removed db.sqlite3 / .env from repo).",
                "Added deploy.sh that preserves VPS DB / .env / WhatsApp session.",
                "Made GitHub repo public again so the VPS can pull updates.",
                "Live DB kept intact throughout.",
            ],
        ),
        (
            "Server memory",
            [
                "Added 2 GB swap.",
                "Reduced maabhargav from 3 workers to 1.",
                "Result: RAM used ~71.1%, available ~28.9% (~1.1 GB).",
                "maabhargav ~205 MB (was ~638 MB); smartledger ~105 MB + WhatsApp ~120 MB.",
            ],
        ),
    ]
    for title, bullets in resolved:
        story.append(Paragraph(title, styles["H2Custom"]))
        items = [
            ListItem(Paragraph(b, styles["BulletBody"]), leftIndent=8) for b in bullets
        ]
        story.append(
            ListFlowable(
                items,
                bulletType="bullet",
                start="•",
                leftIndent=12,
                spaceBefore=0,
                spaceAfter=4,
            )
        )

    story.append(Paragraph("Before → After", styles["H1Custom"]))
    table_data = [
        [
            Paragraph("<b>Metric</b>", styles["BodyCustom"]),
            Paragraph("<b>Before</b>", styles["BodyCustom"]),
            Paragraph("<b>After</b>", styles["BodyCustom"]),
        ],
        ["WhatsApp Node CPU", "~65%", "~1–2%"],
        ["Smartledger site", "502 / unstable at times", "200"],
        ["Smartledger Gunicorn", "many stacks (~675 MB)", "2 procs (~105 MB)"],
        ["maabhargav RAM", "~638 MB (3 workers)", "~205 MB (1 worker)"],
        ["RAM used", "~94%", "~71%"],
        ["RAM available", "~6%", "~29%"],
        ["Swap", "none", "2 GB enabled"],
    ]
    table = Table(table_data, colWidths=[55 * mm, 55 * mm, 55 * mm])
    table.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, 0), colors.HexColor("#F3F4F6")),
                ("GRID", (0, 0), (-1, -1), 0.4, colors.HexColor("#D1D5DB")),
                ("VALIGN", (0, 0), (-1, -1), "TOP"),
                ("LEFTPADDING", (0, 0), (-1, -1), 6),
                ("RIGHTPADDING", (0, 0), (-1, -1), 6),
                ("TOPPADDING", (0, 0), (-1, -1), 5),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 5),
                ("FONTSIZE", (0, 1), (-1, -1), 9),
            ]
        )
    )
    story.append(table)

    story.append(Paragraph("Still Open / Recommendations", styles["H1Custom"]))
    recs = [
        "Make maabhargav’s --workers 1 permanent in its systemd unit so reboot does not restore 3 workers.",
        "Reduce workers on other heavy apps if needed: jk, kushnath, curevice.",
        "Stop unused apps (example: curevicetest) if not required.",
        "Prefer one Gunicorn start method for Smartledger (systemd or a script) to avoid duplicate processes after manual restarts.",
        "This VPS hosts many Django apps on 1 CPU / 3.8 GB RAM. If limits return, move some sites or upgrade the plan.",
    ]
    story.append(
        ListFlowable(
            [ListItem(Paragraph(b, styles["BulletBody"]), leftIndent=8) for b in recs],
            bulletType="bullet",
            start="•",
            leftIndent=12,
        )
    )

    story.append(Paragraph("Current Healthy State (Smartledger)", styles["H1Custom"]))
    health = [
        "Site responds 200 on /run/smartledger.sock",
        "WhatsApp connected (918053405232)",
        "One WhatsApp Node process",
        "One Smartledger Gunicorn worker set",
        "Database and .env preserved",
    ]
    story.append(
        ListFlowable(
            [ListItem(Paragraph(b, styles["BulletBody"]), leftIndent=8) for b in health],
            bulletType="bullet",
            start="•",
            leftIndent=12,
        )
    )

    story.append(Spacer(1, 14))
    story.append(HRFlowable(width="100%", thickness=0.6, color=colors.HexColor("#D1D5DB")))
    story.append(Spacer(1, 6))
    story.append(
        Paragraph(
            "Generated for Smartledger VPS recovery — 5 Dec 2026",
            styles["Small"],
        )
    )

    doc.build(story)
    print(out)
    print(f"bytes={out.stat().st_size}")


if __name__ == "__main__":
    main()

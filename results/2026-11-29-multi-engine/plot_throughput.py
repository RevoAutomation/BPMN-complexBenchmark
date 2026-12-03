"""Plot the valid benchmark throughput measurements stored alongside this script."""
import json
from pathlib import Path

import matplotlib.pyplot as plt
from matplotlib.ticker import MaxNLocator, StrMethodFormatter

HERE = Path(__file__).resolve().parent
ENGINES = (
    ("rapidoris", "RevoDB", "#1768ac"),
    ("cibseven", "CIB seven", "#4f7667"),
    ("operaton", "Operaton", "#8556a6"),
    ("flowable", "Flowable", "#ab5920"),
    ("kogito", "Kogito", "#5176a0"),
)
INVOICE = "BPMN-PDF-INVOICE"
WORKLOADS = ("A", "B", "BPMN-Warehouse", "BPMN-Broker", INVOICE)


def plot():
    data = json.loads((HERE / "comparison.json").read_text())
    rows = {(row["workload"], row["engine"]): row for row in data["results"]}
    sweep_path = HERE.parent / "2026-11-30-kogito-concurrency" / "sweep.json"
    sweep = json.loads(sweep_path.read_text())
    for workload in ("A", "B"):
        valid_cases = [
            case for name, case in sweep["cases"].items()
            if name.startswith(f"Simple-{workload}-") and case["status"] == "completed"
        ]
        best = max(valid_cases, key=lambda case: case["throughput"])
        row = rows[workload, "kogito"]
        if best["throughput"] > row["completionsPerSecond"]:
            rows[workload, "kogito"] = dict(row, completionsPerSecond=best["throughput"], sweepPeak=True)
    invoice_dir = HERE.parent / "2026-12-01-pdf-invoice"
    java = json.loads((invoice_dir / "java-3100.json").read_text())
    revodb = json.loads((invoice_dir / "revodb-31000.json").read_text())
    invoice_runs = {"rapidoris": revodb, **java["results"]}
    for engine, run in invoice_runs.items():
        measurement = run["measurement"]
        if measurement["correct"] != measurement["completed"]:
            raise ValueError(f"{engine} has incorrect invoices in its measured cohort")
        rows[INVOICE, engine] = {
            "status": "completed",
            "completionsPerSecond": measurement["invoicesPerSecond"],
        }
    for engine in java["notScored"]:
        rows[INVOICE, engine] = {"status": "Unscored (run stopped)"}

    fig, axes = plt.subplots(3, 2, figsize=(11, 9.2), sharey=True)
    fig.subplots_adjust(left=.12, right=.98, top=.87, bottom=.15, hspace=.45, wspace=.13)
    fig.suptitle("BPMN benchmark throughput", fontsize=22, fontweight="bold", y=.98)
    fig.text(.5, .925, "Preliminary results · November 29–December 1, 2026",
             ha="center", color="#42566b")
    for ax, workload in zip(axes.flat, WORKLOADS):
        ax.set_title(f"BPMN-Simple-{workload}" if len(workload) == 1 else workload, loc="left",
                     fontweight="bold", pad=10)
        if workload == "BPMN-Broker" and not any((workload, engine) in rows for engine, _, _ in ENGINES):
            ax.set_axis_off()
            ax.text(.02, .55, "Public synthetic profile\nReference results pending", transform=ax.transAxes,
                    color="#42566b", fontsize=12, linespacing=1.5)
            continue
        highest = max(rows[workload, engine]["completionsPerSecond"]
                      for engine, _, _ in ENGINES if rows[workload, engine]["status"] == "completed")
        ax.set_xlim(0, highest * 1.24)
        ax.set_ylim(len(ENGINES) - .45, -.55)
        ax.set_yticks(range(len(ENGINES)), [name for _, name, _ in ENGINES])
        ax.xaxis.set_major_locator(MaxNLocator(nbins=5, integer=True))
        ax.xaxis.set_major_formatter(StrMethodFormatter("{x:,.0f}"))
        ax.minorticks_off()
        ax.grid(axis="x", color="#d8e1eb")
        ax.tick_params(length=0, pad=6)
        ax.spines[:].set_visible(False)
        for index, (engine, _, color) in enumerate(ENGINES):
            row = rows[workload, engine]
            if row["status"] != "completed":
                status = {"failed": "Failed", "no_adapter": "No adapter"}.get(row["status"], row["status"])
                ax.annotate(status, (highest * .02, index), color="#546477", va="center", fontsize=9)
                continue
            rate = row["completionsPerSecond"]
            ax.barh(index, rate, height=.56, color=color, zorder=3)
            marker = "†" if row.get("sweepPeak") else ("*" if row.get("sourceRun") else "")
            ax.annotate(f"{rate:,.2f}{marker}", (rate, index), xytext=(7, 0),
                        textcoords="offset points", ha="left",
                        va="center", fontsize=9, color="#1b3043")
    axes[2, 0].set_xlabel("Correctly posted invoices per second", labelpad=8)
    note = axes[2, 1]
    note.set_axis_off()
    note.text(.04, .91, "BPMN-PDF-INVOICE run sizes", transform=note.transAxes,
              fontsize=11, fontweight="bold", color="#1b3043")
    note.text(.04, .69,
              f"RevoDB: {revodb['warmup']['completed']:,} warm-up PDFs and "
              f"{revodb['measurement']['completed']:,} measured invoices.\n"
              f"Java engines: {java['results']['cibseven']['warmup']['completed']:,} warm-up PDFs and "
              f"{java['results']['cibseven']['measurement']['completed']:,}\n"
              "measured invoices scheduled.\n"
              "Four concurrent clients per engine. Separate validated cohorts.",
              transform=note.transAxes, fontsize=9, linespacing=1.6,
              color="#42566b", va="top")
    fig.text(.5, .057, "Rates per second · Linear axes from zero · Each panel has its own scale",
             ha="center", fontsize=10)
    if data.get("followUpRuns"):
        fig.text(.5, .032, "* Operaton follow-up with original settings", ha="center", fontsize=9)
    fig.text(.5, .012, "† Best Kogito follow-up at 50 clients, measured for 60 seconds", ha="center", fontsize=9)
    fig.savefig(HERE / "throughput.png", dpi=180, facecolor="white")


if __name__ == "__main__":
    plot()

"""Generate fixed, synthetic Factur-X PDFs and independently calculated outcomes."""
import argparse
from collections import defaultdict
from hashlib import sha256
from importlib.metadata import version
from io import BytesIO
import json
from pathlib import Path
from random import Random

from facturx import generate_from_binary, get_xml_from_pdf
from PIL import ImageCms
from pypdf import PdfWriter
from pypdf.generic import ArrayObject, DecodedStreamObject, DictionaryObject, NameObject, NumberObject, TextStringObject
from reportlab.lib.pagesizes import A4
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.pdfgen.canvas import Canvas

FORMAT = 1
PROFILE = "EN16931"
SELLER = {"name": "Benchmark Lieferant GmbH", "vatId": "DE123456789"}
BUYER = {"name": "Benchmark Einkauf GmbH", "vatId": "DE222222222"}
EXEMPTION = "Steuerfreie Leistung nach § 4 UStG (synthetischer Testfall)"
CASES = (
    ("standard", (("S", 19),), ["01"]),
    ("mixed-rate", (("S", 19), ("S", 7)), ["02"]),
    ("exempt", (("E", 0),), ["04"]),
    ("mixed-zero", (("Z", 0), ("S", 19)), ["09"]),
)
FONT = "InvoiceSans"


def euros(cents):
    return f"{cents // 100}.{cents % 100:02d}"


def invoice_xml(number, lines, taxes, net, vat):
    parts = ['''<?xml version="1.0" encoding="UTF-8"?>
<rsm:CrossIndustryInvoice xmlns:rsm="urn:un:unece:uncefact:data:standard:CrossIndustryInvoice:100"
    xmlns:ram="urn:un:unece:uncefact:data:standard:ReusableAggregateBusinessInformationEntity:100"
    xmlns:udt="urn:un:unece:uncefact:data:standard:UnqualifiedDataType:100">
  <rsm:ExchangedDocumentContext><ram:GuidelineSpecifiedDocumentContextParameter>
    <ram:ID>urn:cen.eu:en16931:2017</ram:ID>
  </ram:GuidelineSpecifiedDocumentContextParameter></rsm:ExchangedDocumentContext>''',
        f'''  <rsm:ExchangedDocument><ram:ID>{number}</ram:ID><ram:TypeCode>380</ram:TypeCode>
    <ram:IssueDateTime><udt:DateTimeString format="102">20261130</udt:DateTimeString></ram:IssueDateTime>
  </rsm:ExchangedDocument><rsm:SupplyChainTradeTransaction>''']
    for index, (category, rate, quantity, unit_price) in enumerate(lines, 1):
        parts.append(f'''    <ram:IncludedSupplyChainTradeLineItem>
      <ram:AssociatedDocumentLineDocument><ram:LineID>{index}</ram:LineID></ram:AssociatedDocumentLineDocument>
      <ram:SpecifiedTradeProduct><ram:Name>Position {index}</ram:Name></ram:SpecifiedTradeProduct>
      <ram:SpecifiedLineTradeAgreement><ram:NetPriceProductTradePrice><ram:ChargeAmount>{euros(unit_price)}</ram:ChargeAmount>
        <ram:BasisQuantity unitCode="H87">1</ram:BasisQuantity>
      </ram:NetPriceProductTradePrice></ram:SpecifiedLineTradeAgreement>
      <ram:SpecifiedLineTradeDelivery><ram:BilledQuantity unitCode="H87">{quantity}</ram:BilledQuantity></ram:SpecifiedLineTradeDelivery>
      <ram:SpecifiedLineTradeSettlement><ram:ApplicableTradeTax><ram:TypeCode>VAT</ram:TypeCode>
        <ram:CategoryCode>{category}</ram:CategoryCode><ram:RateApplicablePercent>{rate}</ram:RateApplicablePercent>
      </ram:ApplicableTradeTax><ram:SpecifiedTradeSettlementLineMonetarySummation>
        <ram:LineTotalAmount>{euros(quantity * unit_price)}</ram:LineTotalAmount>
      </ram:SpecifiedTradeSettlementLineMonetarySummation></ram:SpecifiedLineTradeSettlement>
    </ram:IncludedSupplyChainTradeLineItem>''')
    parts.append(f'''    <ram:ApplicableHeaderTradeAgreement><ram:BuyerReference>BENCHMARK</ram:BuyerReference>
      <ram:SellerTradeParty><ram:Name>{SELLER["name"]}</ram:Name><ram:PostalTradeAddress>
        <ram:PostcodeCode>30159</ram:PostcodeCode><ram:LineOne>Musterstraße 1</ram:LineOne>
        <ram:CityName>Hannover</ram:CityName><ram:CountryID>DE</ram:CountryID>
      </ram:PostalTradeAddress><ram:SpecifiedTaxRegistration><ram:ID schemeID="VA">{SELLER["vatId"]}</ram:ID></ram:SpecifiedTaxRegistration></ram:SellerTradeParty>
      <ram:BuyerTradeParty><ram:Name>{BUYER["name"]}</ram:Name><ram:PostalTradeAddress>
        <ram:PostcodeCode>31157</ram:PostcodeCode><ram:LineOne>Beispielweg 2</ram:LineOne>
        <ram:CityName>Sarstedt</ram:CityName><ram:CountryID>DE</ram:CountryID>
      </ram:PostalTradeAddress><ram:SpecifiedTaxRegistration><ram:ID schemeID="VA">{BUYER["vatId"]}</ram:ID></ram:SpecifiedTaxRegistration></ram:BuyerTradeParty>
    </ram:ApplicableHeaderTradeAgreement><ram:ApplicableHeaderTradeDelivery/>
    <ram:ApplicableHeaderTradeSettlement><ram:InvoiceCurrencyCode>EUR</ram:InvoiceCurrencyCode>''')
    for (category, rate), (basis, tax) in taxes.items():
        exemption = f"<ram:ExemptionReason>{EXEMPTION}</ram:ExemptionReason>" if category == "E" else ""
        parts.append(f'''      <ram:ApplicableTradeTax><ram:CalculatedAmount>{euros(tax)}</ram:CalculatedAmount>
        <ram:TypeCode>VAT</ram:TypeCode>{exemption}<ram:BasisAmount>{euros(basis)}</ram:BasisAmount>
        <ram:CategoryCode>{category}</ram:CategoryCode><ram:RateApplicablePercent>{rate}</ram:RateApplicablePercent>
      </ram:ApplicableTradeTax>''')
    parts.append(f'''      <ram:SpecifiedTradePaymentTerms><ram:Description>Zahlbar bis 14.12.2026.</ram:Description>
        <ram:DueDateDateTime><udt:DateTimeString format="102">20261214</udt:DateTimeString></ram:DueDateDateTime>
      </ram:SpecifiedTradePaymentTerms>
      <ram:SpecifiedTradeSettlementHeaderMonetarySummation>
        <ram:LineTotalAmount>{euros(net)}</ram:LineTotalAmount><ram:TaxBasisTotalAmount>{euros(net)}</ram:TaxBasisTotalAmount>
        <ram:TaxTotalAmount currencyID="EUR">{euros(vat)}</ram:TaxTotalAmount><ram:GrandTotalAmount>{euros(net + vat)}</ram:GrandTotalAmount>
        <ram:DuePayableAmount>{euros(net + vat)}</ram:DuePayableAmount>
      </ram:SpecifiedTradeSettlementHeaderMonetarySummation>
    </ram:ApplicableHeaderTradeSettlement>
  </rsm:SupplyChainTradeTransaction>
</rsm:CrossIndustryInvoice>''')
    return "\n".join(parts).encode("utf-8")


def invoice_pdf(number, lines, taxes, net, vat, icc_profile):
    buffer = BytesIO()
    canvas = Canvas(buffer, pagesize=A4, pdfVersion=(1, 7), initialFontName=FONT, invariant=True)
    canvas.setFont(FONT, 18)
    canvas.drawString(48, 786, f"Testrechnung {number}")
    canvas.setFont(FONT, 10)
    canvas.drawString(48, 758, f"Verkäufer: {SELLER['name']} · {SELLER['vatId']}")
    canvas.drawString(48, 741, "Musterstraße 1 · 30159 Hannover")
    canvas.drawString(48, 722, f"Käufer: {BUYER['name']} · {BUYER['vatId']}")
    canvas.drawString(48, 705, "Beispielweg 2 · 31157 Sarstedt")
    canvas.drawString(48, 682, "Rechnungsdatum: 30.11.2026 · Fällig am: 14.12.2026 · Währung: EUR")
    canvas.drawString(48, 652, "Position")
    for x, label in ((280, "Menge"), (365, "Einzelpreis"), (450, "USt."), (540, "Netto")):
        canvas.drawRightString(x, 652, label)
    y = 633
    for index, (category, rate, quantity, unit_price) in enumerate(lines, 1):
        canvas.drawString(48, y, f"Position {index}")
        for x, value in ((280, str(quantity)), (365, euros(unit_price)), (450, f"{category} {rate}%"),
                         (540, euros(quantity * unit_price))):
            canvas.drawRightString(x, y, value)
        y -= 15
    y -= 12
    for (category, rate), (basis, tax) in taxes.items():
        canvas.drawString(48, y, f"USt. {category} {rate}% auf {euros(basis)} EUR")
        canvas.drawRightString(540, y, euros(tax))
        y -= 15
    if ("E", 0) in taxes:
        canvas.drawString(48, y, EXEMPTION)
        y -= 15
    for label, amount in (("Netto", net), ("Umsatzsteuer", vat), ("Zahlbetrag", net + vat)):
        canvas.drawString(48, y, label)
        canvas.drawRightString(540, y, f"{euros(amount)} EUR")
        y -= 15
    canvas.save()
    buffer.seek(0)
    writer = PdfWriter(clone_from=buffer)
    profile = DecodedStreamObject()
    profile.set_data(icc_profile)
    profile[NameObject("/N")] = NumberObject(3)
    intent = DictionaryObject({
        NameObject("/Type"): NameObject("/OutputIntent"),
        NameObject("/S"): NameObject("/GTS_PDFA1"),
        NameObject("/OutputConditionIdentifier"): TextStringObject("sRGB"),
        NameObject("/DestOutputProfile"): profile,
    })
    writer.root_object[NameObject("/OutputIntents")] = ArrayObject([intent])
    output = BytesIO()
    writer.write(output)
    return output.getvalue()


def generate(output, seed, warmup, measured, font):
    output.mkdir(parents=True, exist_ok=True)
    if any(output.iterdir()):
        raise ValueError(f"Choose an empty corpus directory: {output}")
    pdfmetrics.registerFont(TTFont(FONT, str(font)))
    icc = ImageCms.ImageCmsProfile(ImageCms.createProfile("sRGB")).tobytes()
    rng = Random(seed)
    entries = []
    for phase, count in (("warmup", warmup), ("measure", measured)):
        cases = [CASES[index % len(CASES)] for index in range(count)]
        rng.shuffle(cases)
        for case, groups, checks in cases:
            number = f"BENCH-{seed}-{len(entries) + 1:08d}"
            lines = [(*groups[index % len(groups)], rng.randint(1, 8), rng.randint(300, 24000))
                     for index in range(rng.randint(3, 10))]
            bases = defaultdict(int)
            for category, rate, quantity, price in lines:
                bases[category, rate] += quantity * price
            taxes = {key: (basis, (basis * key[1] + 50) // 100) for key, basis in sorted(bases.items())}
            net = sum(bases.values())
            vat = sum(tax for _, tax in taxes.values())
            xml = invoice_xml(number, lines, taxes, net, vat)
            pdf = generate_from_binary(invoice_pdf(number, lines, taxes, net, vat, icc), xml,
                                       lang="de-DE", afrelationship="alternative")
            _, embedded = get_xml_from_pdf(BytesIO(pdf), check_xsd=False)
            if embedded != xml:
                raise ValueError(f"Embedded XML differs from generated XML: {number}")
            filename = number + ".pdf"
            (output / filename).write_bytes(pdf)
            matched_checks = checks + ["12"] if any(qty * price >= 100_000 for _, _, qty, price in lines) else checks
            entries.append({
                "file": filename, "invoiceNumber": number, "phase": phase, "case": case,
                "pdfSha256": sha256(pdf).hexdigest(), "xmlSha256": sha256(xml).hexdigest(),
                "expected": {
                    "outcome": "posted", "lineCount": len(lines), "matchedChecks": matched_checks,
                    "netCents": net, "vatCents": vat, "grossCents": net + vat,
                    "taxGroups": [{"category": category, "rate": rate, "basisCents": basis, "vatCents": tax}
                                  for (category, rate), (basis, tax) in taxes.items()],
                },
            })
    manifest = {"format": FORMAT, "seed": seed, "profile": PROFILE,
                "seller": SELLER, "buyer": BUYER, "fontSha256": sha256(font.read_bytes()).hexdigest(),
                "dependencies": {name: version(name) for name in ("factur-x", "reportlab", "pypdf", "pillow")},
                "files": entries}
    (output / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")


def main():
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.ArgumentDefaultsHelpFormatter)
    parser.add_argument("output", type=Path)
    parser.add_argument("--seed", type=int, default=20261201)
    parser.add_argument("--warmup", type=int, default=100, help="Size of the warm-up reserve")
    parser.add_argument("--measure", type=int, default=3000, help="Size of the measurement reserve")
    parser.add_argument("--font", type=Path, default=Path("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"))
    args = parser.parse_args()
    if args.seed < 0 or args.warmup < 0 or args.measure < 1:
        parser.error("Use a nonnegative seed and warm-up count and a positive measurement count.")
    generate(args.output, args.seed, args.warmup, args.measure, args.font)


if __name__ == "__main__":
    main()

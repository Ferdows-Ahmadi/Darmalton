"""Branch-scoped, non-cacheable counter endpoints. Prices and totals always come from the server."""

from datetime import date

from django.db import IntegrityError
from django.db.models import Case, Prefetch, Q, When
from django.shortcuts import get_object_or_404
from django.utils import timezone
from drf_spectacular.types import OpenApiTypes
from drf_spectacular.utils import extend_schema
from rest_framework import serializers
from rest_framework.exceptions import PermissionDenied, ValidationError
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from accounts.models import User
from catalog.models import AutomaticPromotion, PharmacyBranch
from catalog.pricing import quote_price
from payments.finance import finance_branches
from prescriptions.models import Prescription

from . import counter
from .delivery import Duty, duties
from .models import CounterLine, CounterTransaction, StoreControls
from .permissions import IsOperationsStaff
from .pharmacy_catalogue import assignments
from .pharmacy_inputs import StrictForm, money


def validated(form, data):
    serializer = form(data=data)
    serializer.is_valid(raise_exception=True)
    return serializer.validated_data


def amount(value):
    return f"{value:.2f}" if value is not None else None


class CounterView(APIView):
    permission_classes = (IsAuthenticated, IsOperationsStaff)

    def finalize_response(self, request, response, *args, **kwargs):
        response = super().finalize_response(request, response, *args, **kwargs)
        response["Cache-Control"] = "private, no-store"
        return response


class Context(CounterView):
    @extend_schema(responses=OpenApiTypes.OBJECT)
    def get(self, request):
        clinical, finance = counter.scope(request.user)
        bank = set(duties(request.user, Duty.FINANCE).values_list("branch_id", flat=True))
        preferred = StoreControls.objects.filter(pk=1).values_list("branch_id", flat=True).first()
        branches = PharmacyBranch.objects.filter(pk__in=set(clinical) | finance).order_by(
            "name", "id"
        )
        return Response(
            dict(
                open=counter.open_for_sales(),
                today=timezone.localdate(),
                branches=[
                    dict(
                        id=b.pk,
                        name=b.name,
                        clinical=b.pk in clinical,
                        finance=b.pk in finance,
                        bank=b.pk in bank,
                        preferred=b.pk == preferred,
                    )
                    for b in branches
                ],
            )
        )


class Find(StrictForm):
    branch = serializers.UUIDField()
    search = serializers.CharField(required=False, allow_blank=True, max_length=180)
    product = serializers.UUIDField(required=False)


class Products(CounterView):
    @extend_schema(parameters=[Find], responses=OpenApiTypes.OBJECT)
    def get(self, request):
        data = validated(Find, request.query_params)
        branch = assignments(request.user).get(data["branch"])
        if not branch:
            raise PermissionDenied()
        q = data.get("search", "")
        items = (
            counter.products()
            .filter(pharmacy_product__isnull=False)
            .exclude(pharmacy_product__selling_unit="")
        )
        if data.get("product"):
            items = items.filter(pk=data["product"])
        if q:
            items = items.filter(
                Q(brand_name__icontains=q)
                | Q(brand_name_dari__icontains=q)
                | Q(brand_name_pashto__icontains=q)
                | Q(generic_name__icontains=q)
                | Q(barcode__iexact=q)
                | Q(sku__iexact=q)
                | Q(strength__icontains=q)
                | Q(generic_name_dari__icontains=q)
                | Q(generic_name_pashto__icontains=q)
            )
        items = items.prefetch_related(
            Prefetch("batches", queryset=counter.eligible(branch), to_attr="eligible_lots")
        ).order_by(Case(When(barcode__iexact=q, then=0), default=1), "brand_name", "pk")[:30]
        allowed = {
            p.medicine_id: p
            for p in counter.approved_offers(branch).filter(medicine_id__in=[m.pk for m in items])
        }
        results = []
        for m in items:
            p = m.pharmacy_product
            lots = m.eligible_lots
            reason = "" if counter.released(m) else "review"
            if not reason and not lots:
                reason = "stock"
            price = lots[0].selling_price if lots else m.list_price
            if not reason and not price:
                reason = "price"
            offer = None
            if not reason and m.pk in allowed:
                quote = quote_price(m, branch=branch, channel="web")
                promo = allowed[m.pk]
                if quote["promotion_id"] == str(promo.pk) and quote["regular_price"] == amount(
                    price
                ):
                    offer = dict(id=promo.pk, name=promo.name, price=quote["selling_price"])
            results.append(
                dict(
                    id=m.id,
                    name=str(m),
                    fa=m.brand_name_dari,
                    ps=m.brand_name_pashto,
                    strength=m.strength,
                    pack=m.pack_size,
                    maker=m.manufacturer.name if m.manufacturer else "",
                    rx=m.prescription_required,
                    unit=p.selling_unit,
                    kind=p.kind,
                    barcode=m.barcode,
                    price=amount(price),
                    available=sum(b.available_quantity for b in lots) if not reason else 0,
                    reason=reason,
                    offer=offer,
                )
            )
        return Response(dict(results=results))


class CustomerSearch(StrictForm):
    branch = serializers.UUIDField()
    search = serializers.CharField(min_length=3, max_length=100, required=False)
    customer = serializers.UUIDField(required=False)


class Customers(CounterView):
    @extend_schema(request=CustomerSearch, responses=OpenApiTypes.OBJECT)
    def post(self, request):
        # Do not place search terms containing contact details in query strings.
        data = validated(CustomerSearch, request.data)
        if data["branch"] not in assignments(request.user):
            raise PermissionDenied()
        users = User.objects.filter(role="CUSTOMER", is_active=True)
        if "customer" in data:
            owner = get_object_or_404(users, pk=data["customer"])
            valid = Prescription.objects.filter(
                customer=owner,
                status="APPROVED",
                expires_at__gt=timezone.now(),
                authorization_order__isnull=True,
                counter_sale__isnull=True,
            ).prefetch_related("authorized_medicines__medicine")
            return Response(
                dict(
                    prescriptions=[
                        dict(
                            id=p.pk,
                            expires=p.expires_at,
                            covers=[
                                dict(
                                    product=a.medicine_id,
                                    quantity=a.max_quantity,
                                    name=str(a.medicine),
                                )
                                for a in p.authorized_medicines.all()
                            ],
                        )
                        for p in valid
                    ]
                )
            )
        q = data.get("search")
        if not q:
            raise ValidationError({"search": "Enter a name or phone number."})
        users = users.filter(
            Q(phone__icontains=q)
            | Q(email__iexact=q)
            | Q(first_name__icontains=q)
            | Q(last_name__icontains=q)
        ).order_by("first_name", "last_name", "pk")[:12]
        return Response(
            dict(
                customers=[
                    dict(id=u.pk, name=u.get_full_name() or u.email, phone=u.phone) for u in users
                ]
            )
        )


class Item(StrictForm):
    product = serializers.UUIDField()
    quantity = serializers.IntegerField(min_value=1, max_value=1_000_000)
    unit = serializers.CharField(max_length=100)


class Purchased(Item):
    unit_cost = money()
    batch_number = serializers.CharField(allow_blank=True, max_length=100, required=False)
    expiry_date = serializers.DateField(allow_null=True, required=False)
    no_expiry = serializers.BooleanField(required=False)


class Sold(Item):
    expected_price = money()
    offer = serializers.UUIDField(required=False, allow_null=True)


class Post(StrictForm):
    key = serializers.UUIDField()
    branch_id = serializers.UUIDField()


class PurchaseForm(Post):
    items = Purchased(many=True, min_length=1, max_length=100)
    purchased_on = serializers.DateField(required=False)
    supplier = serializers.CharField(max_length=180, required=False, allow_blank=True)
    invoice = serializers.CharField(max_length=100, required=False, allow_blank=True)
    notes = serializers.CharField(max_length=500, required=False, allow_blank=True)
    method = serializers.ChoiceField(choices=["CASH", "CREDIT"], required=False)


class SaleForm(Post):
    items = Sold(many=True, min_length=1, max_length=100)
    customer_id = serializers.UUIDField(required=False, allow_null=True)
    prescription_id = serializers.UUIDField(required=False, allow_null=True)
    method = serializers.ChoiceField(choices=["CASH", "BANK"], required=False)
    received = money(required=False, allow_null=True)
    payment_reference = serializers.CharField(max_length=100, required=False, allow_blank=True)


class RefundForm(Post):
    original_id = serializers.UUIDField()
    notes = serializers.CharField(max_length=500)
    payment_reference = serializers.CharField(max_length=100, required=False, allow_blank=True)


class Completion(StrictForm):
    line_id = serializers.UUIDField()
    batch_number = serializers.CharField(max_length=100)
    expiry_date = serializers.DateField()


class HistoryQuery(StrictForm):
    branch = serializers.UUIDField(required=False)
    kind = serializers.ChoiceField(choices=CounterTransaction.Kind.values, required=False)
    search = serializers.CharField(max_length=100, required=False, allow_blank=True)
    start = serializers.DateField(required=False)
    end = serializers.DateField(required=False)
    page = serializers.IntegerField(min_value=1, max_value=100000, default=1)
    product = serializers.UUIDField(required=False)
    customer = serializers.UUIDField(required=False)
    held = serializers.BooleanField(required=False)
    key = serializers.UUIDField(required=False)


def receipts(actor):
    clinical, finance = counter.scope(actor)
    # Branch finance can review posted amounts. Clinical staff see their own sales
    # and their branch's purchase and holding records, not pharmacy-wide takings.
    visible = Q(branch_id__in=finance) | (
        Q(branch_id__in=clinical) & (Q(actor=actor) | Q(kind="PURCHASE"))
    )
    return CounterTransaction.objects.filter(visible).select_related("branch", "original", "refund")


def summary(row):
    return dict(
        id=row.pk,
        kind=row.kind,
        branch=row.branch_id,
        branch_name=row.branch.name,
        reference=row.reference,
        date=row.date,
        at=row.created_at,
        method=row.method,
        total=amount(row.total),
        refunded=getattr(row, "refund", None) is not None,
        original=row.original.reference if row.original else "",
        supplier=row.supplier,
        invoice=row.invoice,
    )


def receipt(actor, pk):
    row = get_object_or_404(receipts(actor), pk=pk)
    clinical, finance = counter.scope(actor)
    lines = []
    for line in row.lines.select_related("movement__batch").order_by("created_at", "pk"):
        lot = line.movement.batch if line.movement_id else None
        lines.append(
            dict(
                id=line.pk,
                product=line.medicine_id,
                name=line.name,
                unit=line.unit,
                quantity=line.quantity,
                unit_price=amount(line.unit_price),
                amount=amount(line.amount),
                batch_number=line.batch_number,
                expiry_date=line.expiry_date if line.expiry_date != date.max else None,
                held=not lot,
                blocked=bool(
                    lot
                    and (
                        not lot.is_active
                        or lot.quality_status != "APPROVED"
                        or lot.expiry_date <= timezone.localdate()
                    )
                ),
            )
        )
    return dict(
        **summary(row),
        lines=lines,
        received=amount(row.received),
        change=amount(row.change),
        subtotal=amount(row.subtotal),
        discount=amount(row.discount),
        notes=row.notes,
        can_finish=row.branch_id in clinical,
        can_refund=row.branch_id in finance
        and row.kind == "SALE"
        and not hasattr(row, "refund")
        and counter.open_for_sales(),
    )


class History(CounterView):
    @extend_schema(parameters=[HistoryQuery], responses=OpenApiTypes.OBJECT)
    def get(self, request):
        p = validated(HistoryQuery, request.query_params)
        qs = receipts(request.user)
        for key, field in (
            ("branch", "branch_id"),
            ("start", "date__gte"),
            ("end", "date__lte"),
            ("kind", "kind"),
            ("customer", "customer_id"),
        ):
            if p.get(key):
                qs = qs.filter(**{field: p[key]})
        if p.get("key"):
            qs = qs.filter(actor=request.user, key=p["key"])
        if p.get("held") or p.get("product"):
            lines = CounterLine.objects.all()
            if p.get("held"):
                lines = lines.filter(movement__isnull=True)
            if p.get("product"):
                lines = lines.filter(medicine_id=p["product"])
            qs = qs.filter(pk__in=lines.values("transaction_id"))
        if q := p.get("search"):
            qs = qs.filter(
                Q(reference__icontains=q)
                | Q(invoice__icontains=q)
                | Q(supplier__icontains=q)
                | Q(lines__name__icontains=q)
            ).distinct()
        offset = (p["page"] - 1) * 30
        rows = list(qs.order_by("-created_at", "-pk")[offset : offset + 31])
        return Response(dict(results=[summary(x) for x in rows[:30]], more=len(rows) > 30))


class Receipt(CounterView):
    @extend_schema(responses=OpenApiTypes.OBJECT)
    def get(self, request, pk):
        return Response(receipt(request.user, pk))


def submit(request, form, post):
    data = validated(form, request.data)
    try:
        row = post(actor=request.user, **data)
    except IntegrityError as exc:
        raise ValidationError({"reference": "Verify the receipt and batch, then retry."}) from exc
    return Response(receipt(request.user, row.pk))


class Purchase(CounterView):
    @extend_schema(request=PurchaseForm, responses=OpenApiTypes.OBJECT)
    def post(self, request):
        return submit(request, PurchaseForm, counter.purchase)


class Sale(CounterView):
    @extend_schema(request=SaleForm, responses=OpenApiTypes.OBJECT)
    def post(self, request):
        return submit(request, SaleForm, counter.sale)


class Refund(CounterView):
    @extend_schema(request=RefundForm, responses=OpenApiTypes.OBJECT)
    def post(self, request):
        return submit(request, RefundForm, counter.refund)


class Complete(CounterView):
    @extend_schema(request=Completion, responses=OpenApiTypes.OBJECT)
    def post(self, request):
        return submit(request, Completion, counter.finish_receipt)


class OfferForm(StrictForm):
    branch_id = serializers.UUIDField()
    offer_id = serializers.UUIDField()
    enabled = serializers.BooleanField()
    version = serializers.DateTimeField()


class Offers(CounterView):
    @extend_schema(responses=OpenApiTypes.OBJECT)
    def get(self, request):
        rows = AutomaticPromotion.objects.select_related("medicine", "counteroffer").filter(
            branch_id__in=finance_branches(request.user),
            channel="web",
            is_development_test=False,
            enabled=True,
            ends_at__gt=timezone.now(),
        )
        result = []
        for row in rows:
            config = getattr(row, "counteroffer", None)
            result.append(
                dict(
                    id=row.pk,
                    name=row.name,
                    product=str(row.medicine),
                    branch=row.branch_id,
                    version=row.updated_at,
                    enabled=bool(config and config.enabled and config.version == row.updated_at),
                    reduction=(
                        f"{row.percent_off}%" if row.percent_off else f"{row.fixed_off} AFN"
                    ),
                    until=row.ends_at,
                )
            )
        return Response(dict(offers=result))

    @extend_schema(request=OfferForm, responses=OpenApiTypes.OBJECT)
    def post(self, request):
        counter.extend_offer(actor=request.user, **validated(OfferForm, request.data))
        return Response(dict(saved=True))

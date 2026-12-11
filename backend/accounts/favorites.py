"""Merge exact saved packs without replacing another client's favorites."""

from django.db import transaction
from drf_spectacular.utils import extend_schema
from rest_framework import generics, permissions, serializers
from rest_framework.exceptions import APIException
from rest_framework.response import Response

from catalog.models import Medicine

from .models import Favorite, User


class FavoritesSerializer(serializers.Serializer):
    medicine_ids = serializers.ListField(child=serializers.UUIDField(), read_only=True)
    unavailable_ids = serializers.ListField(
        child=serializers.UUIDField(), read_only=True, required=False
    )


class FavoriteChanges(serializers.Serializer):
    add = serializers.ListField(child=serializers.UUIDField(), max_length=500, required=False)
    remove = serializers.ListField(child=serializers.UUIDField(), max_length=500, required=False)

    def validate(self, attrs):
        if set(attrs.get("add", ())) & set(attrs.get("remove", ())):
            raise serializers.ValidationError("A pack cannot be both added and removed.")
        return attrs


class FavoriteOwnerChanged(APIException):
    status_code = 409
    default_detail = "The signed-in account changed. Refresh favorites and try again."


class FavoritesView(generics.GenericAPIView):
    permission_classes = [permissions.IsAuthenticated]
    serializer_class = FavoritesSerializer

    def initial(self, request, *args, **kwargs):
        super().initial(request, *args, **kwargs)
        owner = request.headers.get("X-Favorites-Owner")
        if owner and owner != str(request.user.pk):
            raise FavoriteOwnerChanged()

    def get(self, request):
        ids = (
            Favorite.objects.filter(user=request.user)
            .order_by("id")
            .values_list("medicine_id", flat=True)
        )
        return Response({"medicine_ids": [str(pk) for pk in ids]})

    @extend_schema(request=FavoriteChanges, responses=FavoritesSerializer)
    @transaction.atomic
    def patch(self, request):
        changes = FavoriteChanges(data=request.data)
        changes.is_valid(raise_exception=True)
        add = set(changes.validated_data.get("add", ()))
        remove = set(changes.validated_data.get("remove", ()))
        User.objects.select_for_update().only("pk").get(pk=request.user.pk)
        available = Medicine.objects.filter(pk__in=add, status=Medicine.Status.ACTIVE).exclude(
            sku__startswith="DEMO-"
        )
        available_ids = set(available.values_list("pk", flat=True))
        Favorite.objects.filter(user=request.user, medicine_id__in=remove).delete()
        Favorite.objects.bulk_create(
            [Favorite(user=request.user, medicine_id=pk) for pk in sorted(available_ids)],
            ignore_conflicts=True,
        )
        result = self.get(request)
        if unavailable := add - available_ids:
            # One obsolete guest ID must not prevent the rest of an offline
            # batch from syncing. This repeats only IDs supplied by this user.
            result.data["unavailable_ids"] = [str(pk) for pk in sorted(unavailable)]
        return result

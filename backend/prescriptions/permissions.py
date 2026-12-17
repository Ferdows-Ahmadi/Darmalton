from rest_framework.permissions import BasePermission

from common.capabilities import has_pharmaceutical_authority


def is_pharmacy_reviewer(user):
    return has_pharmaceutical_authority(user)


class IsPharmacistOrAdministrator(BasePermission):
    def has_permission(self, request, view):
        return is_pharmacy_reviewer(request.user)

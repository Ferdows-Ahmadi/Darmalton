from rest_framework.exceptions import ValidationError
from rest_framework.views import exception_handler

from .security_copy import security_message


def api_exception_handler(exc, context):
    response = exception_handler(exc, context)
    if response is None:
        return response

    code = getattr(exc, "default_code", "request_error")
    if isinstance(exc, ValidationError) and isinstance(response.data, dict):
        fields = response.data
        message = "Please correct the highlighted fields."
    elif isinstance(exc, ValidationError) and isinstance(response.data, list):
        fields = {"non_field_errors": response.data}
        message = str(response.data[0]) if response.data else "The request could not be completed."
    else:
        fields = {}
        if isinstance(response.data, dict):
            detail = response.data.get("detail")
            message = str(detail) if detail else "The request could not be completed."
        else:
            message = "The request could not be completed."

    request = context.get("request")
    message = security_message(code, request) or message
    for field, errors in fields.items():
        if not isinstance(errors, list):
            continue
        for index, error in enumerate(errors):
            localized = security_message(getattr(error, "code", None), request)
            if localized:
                fields[field][index] = localized
                message = localized
    response.data = {"error": {"code": str(code), "message": message, "fields": fields}}
    return response

from django.conf import settings
from django.core.files.base import ContentFile
from django.core.files.storage import FileSystemStorage
from django.utils.deconstruct import deconstructible

from accounts.private_keys import private_cipher

PREFIX = b"DARMALTON-PRIVATE-V1\n"


@deconstructible
class PrivatePrescriptionStorage(FileSystemStorage):
    def __init__(self):
        super().__init__(base_url=None, file_permissions_mode=0o600)

    @property
    def base_location(self):
        return settings.PRIVATE_MEDIA_ROOT

    def _clear_cached_properties(self, setting, **kwargs):
        if setting == "PRIVATE_MEDIA_ROOT":
            self.__dict__.pop("location", None)
            return
        super()._clear_cached_properties(setting=setting, **kwargs)

    def url(self, name):
        raise ValueError("Private documents require an authorized read.")

    def _save(self, name, content):
        if settings.PRODUCTION or settings.PRIVATE_KEY_FILE:
            cipher = private_cipher("darmalton-private-file-v1")
            content.seek(0)
            encrypted = cipher.encrypt(content.read())
            content = ContentFile(PREFIX + encrypted, name=name)
        return super()._save(name, content)

    def _open(self, name, mode="rb"):
        if mode != "rb":
            raise ValueError("Private documents are immutable.")
        with super()._open(name, mode) as source:
            prefix = source.read(len(PREFIX))
            if prefix == PREFIX:
                cipher = private_cipher("darmalton-private-file-v1")
                return ContentFile(cipher.decrypt(source.read()), name=name)
            if settings.PRODUCTION:
                raise OSError("Private document awaits protected migration.")
            source.seek(0)
            return ContentFile(source.read(), name=name)


private_prescription_storage = PrivatePrescriptionStorage()

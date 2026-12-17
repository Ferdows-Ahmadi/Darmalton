FROM python:3.13.7-slim-trixie AS dependencies

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1

WORKDIR /app

RUN addgroup --system --gid 10001 darmalton \
    && adduser --system --uid 10001 --ingroup darmalton --home /app darmalton

COPY requirements.txt /tmp/requirements.txt
RUN pip install --upgrade pip && pip install -r /tmp/requirements.txt

FROM dependencies AS application

COPY . /app/
RUN chmod -R a+rX /app \
    && mkdir -p /app/media /app/private_media /app/staticfiles \
    && python manage.py collectstatic --noinput \
    && chown -R darmalton:darmalton /app/media /app/private_media /app/staticfiles

EXPOSE 8000

ENTRYPOINT ["python", "/app/production_entrypoint.py"]
CMD ["gunicorn", "pharmacy.wsgi:application", "--bind", "0.0.0.0:8000", "--workers", "3", "--timeout", "60", "--error-logfile", "-"]

FROM dependencies AS recovery
RUN sed -i 's|http://deb.debian.org|https://deb.debian.org|g' /etc/apt/sources.list.d/debian.sources \
    && apt-get -o Acquire::Retries=3 -o APT::Update::Error-Mode=any update \
    && apt-get install -y --no-install-recommends postgresql-client-17 gnupg \
    && rm -rf /var/lib/apt/lists/*
COPY --from=application /app/ /app/
ENTRYPOINT ["python", "manage.py", "recovery_bundle"]
USER 10001:10001

FROM application AS server

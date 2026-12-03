FROM postgres:17@sha256:223efeb196329b55b3b9a13db144956411dbc18e727e59f681c3e0aede6475cf
COPY .rapidoris/postgres/hugo_native.so /usr/lib/postgresql/17/lib/
COPY .rapidoris/postgres/hugo_native.control .rapidoris/postgres/hugo_native--1.0.sql /usr/share/postgresql/17/extension/
COPY .rapidoris/postgres/db/ /opt/rapidoris/db/
COPY .rapidoris/postgres/runtime-role.sql /opt/rapidoris/runtime-role.sql
COPY .rapidoris/postgres/init.sh /docker-entrypoint-initdb.d/10-rapidoris.sh

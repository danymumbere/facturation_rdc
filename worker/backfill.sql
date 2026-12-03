-- À exécuter une seule fois si des données existaient AVANT l'ajout des tables relationnelles :
--   wrangler d1 execute facturation --remote --file=backfill.sql
INSERT OR REPLACE INTO subscribers (id, client_no, name, utility, category, quarter, meter_no, status, prepaid, archived, last_index, updated_at)
SELECT id, json_extract(data,'$.clientNo'), json_extract(data,'$.name'), json_extract(data,'$.utility'), json_extract(data,'$.category'),
       json_extract(data,'$.quarter'), json_extract(data,'$.meterNo'), json_extract(data,'$.status'),
       COALESCE(json_extract(data,'$.prepaid'),0), COALESCE(json_extract(data,'$.archived'),0), COALESCE(json_extract(data,'$.lastIndex'),0), updated_at
FROM docs WHERE kind='sub';

INSERT OR REPLACE INTO invoices (id, number, sub_id, utility, kind, period, ht, tva, penalty, total, cancelled, date, due, updated_at)
SELECT id, json_extract(data,'$.number'), json_extract(data,'$.subId'), json_extract(data,'$.utility'), json_extract(data,'$.kind'), json_extract(data,'$.period'),
       COALESCE(json_extract(data,'$.ht'),0), COALESCE(json_extract(data,'$.tva'),0), COALESCE(json_extract(data,'$.penalty'),0),
       COALESCE(json_extract(data,'$.ht'),0) + COALESCE(json_extract(data,'$.tva'),0) + COALESCE(json_extract(data,'$.penalty'),0),
       COALESCE(json_extract(data,'$.cancelled'),0), json_extract(data,'$.date'), json_extract(data,'$.due'), updated_at
FROM docs WHERE kind='invoice';

INSERT OR REPLACE INTO payments (id, invoice_id, sub_id, amount_cdf, method, agent, date, updated_at)
SELECT id, json_extract(data,'$.invoiceId'), json_extract(data,'$.subId'), COALESCE(json_extract(data,'$.amountCdf'),0),
       json_extract(data,'$.method'), json_extract(data,'$.agent'), json_extract(data,'$.date'), updated_at
FROM docs WHERE kind='payment';

INSERT OR REPLACE INTO readings (id, sub_id, invoice_id, period, old_index, new_index, consumption, anomaly, lat, lng, photo_id, agent, date, updated_at)
SELECT id, json_extract(data,'$.subId'), json_extract(data,'$.invoiceId'), json_extract(data,'$.period'), COALESCE(json_extract(data,'$.oldIndex'),0),
       COALESCE(json_extract(data,'$.newIndex'),0), COALESCE(json_extract(data,'$.consumption'),0), json_extract(data,'$.anomaly'),
       json_extract(data,'$.lat'), json_extract(data,'$.lng'), json_extract(data,'$.photoId'), json_extract(data,'$.agent'), json_extract(data,'$.date'), updated_at
FROM docs WHERE kind='reading';

from pyspark.sql import functions as F
from pyspark.sql.types import StringType

V4_REQUIRED = {"eventId", "name", "ts", "uid", "sid"}
V5_REQUIRED = {"event_id", "event_name", "event_timestamp", "user", "session"}


def _schema_expr(keys_col):

    def has_all(required):
        lit_arr = F.array(*[F.lit(k) for k in sorted(required)])
        return F.size(F.array_except(lit_arr, keys_col)) == 0

    return (
        F.when(has_all(V4_REQUIRED), F.lit("v4"))
        .when(has_all(V5_REQUIRED), F.lit("v5"))
        .otherwise(F.lit(None).cast(StringType()))
    )


def _gj(col, path):
    return F.get_json_object(col, path)


def normalize_known(judged):
    raw = F.col("raw_payload")
    is_v4 = F.col("schema_ver") == "v4"
    event_ts_utc = F.when(
        is_v4,
        (_gj(raw, "$.ts").cast("double") / 1000).cast("timestamp"),
    ).otherwise(
        F.to_timestamp(_gj(raw, "$.event_timestamp"))
    )
    return (
        judged.withColumn("event_ts_utc", event_ts_utc)
        .withColumn(
            "event_date_jst",
            F.to_date(F.from_utc_timestamp(F.col("event_ts_utc"), "Asia/Tokyo")),
        )
        .withColumn(
            "event_id",
            F.when(is_v4, _gj(raw, "$.eventId")).otherwise(_gj(raw, "$.event_id")),
        )
        .withColumn(
            "event_name",
            F.when(is_v4, _gj(raw, "$.name")).otherwise(_gj(raw, "$.event_name")),
        )
        .withColumn(
            "anonymous_id",
            F.when(is_v4, _gj(raw, "$.uid")).otherwise(_gj(raw, "$.user.anonymous_id")),
        )
        .withColumn(
            "member_id_hash",
            F.when(is_v4, _gj(raw, "$.memberHash")).otherwise(
                _gj(raw, "$.user.member_id_hash")
            ),
        )
        .withColumn(
            "session_id",
            F.when(is_v4, _gj(raw, "$.sid")).otherwise(_gj(raw, "$.session.session_id")),
        )
        .withColumn(
            "platform",
            F.when(is_v4, F.split(_gj(raw, "$.os"), " ")[0]).otherwise(
                _gj(raw, "$.device.platform")
            ),
        )
        .withColumn(
            "app_version",
            F.when(is_v4, _gj(raw, "$.appVer")).otherwise(_gj(raw, "$.device.app_version")),
        )
        .withColumn(
            "order_id",
            F.when(is_v4, _gj(raw, "$.orderNo")).otherwise(_gj(raw, "$.params.order_id")),
        )
        .select(
            "event_id",
            "event_ts_utc",
            "event_date_jst",
            "event_name",
            "anonymous_id",
            "member_id_hash",
            "session_id",
            "platform",
            "app_version",
            "order_id",
            "schema_ver",
            "raw_payload",
        )
    )


def _merge_into(df, table, key_col):
    from delta.tables import DeltaTable

    if spark.catalog.tableExists(table):
        (
            DeltaTable.forName(spark, table)
            .alias("t")
            .merge(df.alias("s"), f"t.{key_col} = s.{key_col}")
            .whenNotMatchedInsertAll()
            .execute()
        )
    else:
        df.write.format("delta").mode("overwrite").saveAsTable(table)


def ingest(bronze_path, silver_table, quarantine_table, source_label):
    raw = (
        spark.read.text(bronze_path)
        .withColumnRenamed("value", "raw_payload")
        .withColumn("source_file", F.lit(source_label))
        .withColumn("ingested_at", F.current_timestamp())
        .withColumn(
            "keys_map",
            F.from_json(F.col("raw_payload"), "map<string,string>"),
        )
        .withColumn("top_level_keys", F.map_keys(F.col("keys_map")))
    )

    judged = raw.withColumn(
        "schema_ver", _schema_expr(F.col("top_level_keys"))
    ).cache()

    known = judged.filter(F.col("schema_ver").isNotNull())
    unknown = judged.filter(F.col("schema_ver").isNull())

    normalized = normalize_known(known)
    invalid_payloads = (
        normalized.filter(
            F.col("event_id").isNull()
            | F.col("event_ts_utc").isNull()
            | F.col("event_name").isNull()
        )
        .select("raw_payload")
        .distinct()
    )
    silver = normalized.join(invalid_payloads, on="raw_payload", how="left_anti")
    invalid = known.join(invalid_payloads, on="raw_payload", how="inner")

    _merge_into(silver, silver_table, "event_id")

    def to_quarantine(df, reason_expr):
        return df.select(
            F.expr("uuid()").alias("quarantine_id"),
            F.col("source_file"),
            F.col("ingested_at"),
            reason_expr.alias("detected_reason"),
            F.col("top_level_keys"),
            F.col("raw_payload"),
            F.lit(False).alias("reprocessed_flag"),
        )

    quarantined = to_quarantine(
        unknown,
        F.when(F.col("raw_payload").isNull(), F.lit("MISSING_PAYLOAD"))
        .when(F.col("keys_map").isNull(), F.lit("INVALID_JSON"))
        .otherwise(F.lit("UNKNOWN_SCHEMA_SIGNATURE")),
    ).unionByName(
        to_quarantine(invalid, F.lit("MISSING_REQUIRED_FIELDS"))
    )
    _merge_into(quarantined, quarantine_table, "raw_payload")

    result = (silver.count(), quarantined.count())
    judged.unpersist()
    return result


def parse_v6(q):
    raw = F.col("raw_payload")
    return (
        q.withColumn("event_ts_utc", F.to_timestamp(_gj(raw, "$.occurred_at")))
        .withColumn(
            "event_date_jst",
            F.to_date(F.from_utc_timestamp(F.col("event_ts_utc"), "Asia/Tokyo")),
        )
        .withColumn("event_id", _gj(raw, "$.event_uuid"))
        .withColumn("event_name", _gj(raw, "$.evt_type"))
        .withColumn("anonymous_id", _gj(raw, "$.payload.anonymous_id"))
        .withColumn("member_id_hash", _gj(raw, "$.payload.member_id_hash"))
        .withColumn("session_id", F.lit(None).cast(StringType()))
        .withColumn("platform", _gj(raw, "$.payload.platform"))
        .withColumn("app_version", _gj(raw, "$.payload.app_version"))
        .withColumn("order_id", F.lit(None).cast(StringType()))
        .withColumn("schema_ver", F.lit("v6"))
        .select(
            *(
                ["quarantine_id"]
                if "quarantine_id" in q.columns
                else []
            ),
            "event_id",
            "event_ts_utc",
            "event_date_jst",
            "event_name",
            "anonymous_id",
            "member_id_hash",
            "session_id",
            "platform",
            "app_version",
            "order_id",
            "schema_ver",
            "raw_payload",
        )
    )


def replay_quarantine(quarantine_table, silver_table, parse_fn):
    q = spark.table(quarantine_table).filter(F.col("reprocessed_flag") == False)
    parsed = parse_fn(q)
    restored = parsed.filter(
        F.col("event_id").isNotNull() & F.col("event_ts_utc").isNotNull()
    )
    n = restored.count()
    if "quarantine_id" in restored.columns:
        restored_ids = restored.select("quarantine_id").distinct()
        silver_part = restored.drop("quarantine_id")
    else:
        restored_ids = (
            restored.select("raw_payload")
            .distinct()
            .join(
                q.select("quarantine_id", "raw_payload"),
                on="raw_payload",
                how="inner",
            )
            .select("quarantine_id")
        )
        silver_part = restored
    _merge_into(silver_part, silver_table, "event_id")
    restored_ids.createOrReplaceTempView("restored_quarantine_ids")
    spark.sql(
        f"""
        MERGE INTO {quarantine_table} AS target
        USING restored_quarantine_ids AS src
        ON target.quarantine_id = src.quarantine_id
        WHEN MATCHED THEN UPDATE SET reprocessed_flag = true
        """
    )
    return n

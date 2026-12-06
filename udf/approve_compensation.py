import fabric.functions as fn

udf = fn.UserDataFunctions()

ALLOWED_STATUSES = ("APPROVED", "EXCLUDED")
ALLOWED_CHANNELS = ("APP_BANNER_ON_NEXT_LAUNCH", "PII_VAULT")


@udf.connection(argName="sqlDB", alias="contosocompdb")
@udf.function()
def approve_compensation(caseId: str, actionStatus: str, couponCode: str, operatorNote: str, operatorEmail: str, deliveryChannel: str, sqlDB: fn.FabricSqlConnection) -> str:
    if actionStatus not in ALLOWED_STATUSES:
        return f"ERROR: invalid actionStatus: {actionStatus}"
    if deliveryChannel and deliveryChannel not in ALLOWED_CHANNELS:
        return f"ERROR: invalid deliveryChannel: {deliveryChannel}"

    conn = sqlDB.connect()
    cursor = conn.cursor()
    try:
        cursor.execute("SELECT incident_id, identity_key, customer_id, action_status FROM dbo.compensation_actions WHERE case_id = ?;", (caseId,))
        row = cursor.fetchone()
        if row is None:
            return f"SKIP: {caseId} not found"
        incident_id, identity_key, customer_id, current_status = row
        if current_status != 'PENDING':
            return f"SKIP: {caseId} already processed"

        if customer_id is None:
            deliveryChannel = "APP_BANNER_ON_NEXT_LAUNCH"

        cursor.execute("SELECT TOP 1 case_id FROM dbo.compensation_actions WITH (UPDLOCK, HOLDLOCK) WHERE incident_id = ? AND case_id <> ? AND action_status IN ('APPROVED', 'SENT') AND (identity_key = ? OR (customer_id IS NOT NULL AND customer_id = ?));", (incident_id, caseId, identity_key, customer_id))
        dup = cursor.fetchone()
        if dup is not None:
            return f"SKIP: {caseId} duplicate of {dup[0]}"

        cursor.execute("UPDATE dbo.compensation_actions SET action_status = ?, coupon_code = NULLIF(?, ''), operator_note = NULLIF(?, ''), operator_email = COALESCE(NULLIF(?, ''), operator_email), delivery_channel = COALESCE(NULLIF(?, ''), delivery_channel), updated_at = SYSUTCDATETIME() WHERE case_id = ? AND action_status = 'PENDING';", (actionStatus, couponCode, operatorNote, operatorEmail, deliveryChannel, caseId))
        affected = cursor.rowcount
        if affected:
            cursor.execute("INSERT INTO dbo.compensation_audit_log (case_id, prev_status, new_status, changed_by, note) VALUES (?, 'PENDING', ?, SYSTEM_USER, ?);", (caseId, actionStatus, operatorNote))
        conn.commit()
        if affected:
            return f"OK: {caseId} -> {actionStatus}"
        return f"SKIP: {caseId} already processed"
    except Exception as exc:
        conn.rollback()
        return f"ERROR: {type(exc).__name__}: {exc}"
    finally:
        cursor.close()
        conn.close()

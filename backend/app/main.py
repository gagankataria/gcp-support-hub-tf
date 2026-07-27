import os
import redis                           # <-- Fixes redis error
import psycopg2                        # <-- Fixes psycopg2 error
from google.cloud import firestore     # <-- Fixes firestore error
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel
from app.ai_service import analyze_ticket_with_gemini

app = FastAPI(title="AI Support Hub API")

PROJECT_ID = os.getenv("PROJECT_ID", "gcp-ai-support-hub-dev")
REGION = os.getenv("REGION", "us-central1")

class TicketRequest(BaseModel):
    ticket_id: str
    user_id: str
    text: str

@app.get("/health")
def health_check():
    return {"status": "healthy"}

@app.post("/api/tickets/analyze")
def analyze_ticket(payload: TicketRequest):
    try:
        ai_result = analyze_ticket_with_gemini(payload.text, PROJECT_ID, REGION)
        return {
            "ticket_id": payload.ticket_id,
            "user_id": payload.user_id,
            "analysis": ai_result
        }
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))

@app.get("/api/test-connections")
def test_connections():
    results = {}

    # 1. Test MemoryStore Redis
    try:
        redis_host = os.getenv("REDIS_HOST")
        redis_auth = os.getenv("REDIS_AUTH")

        if not redis_host or redis_host.startswith("10.x"):
            raise ValueError("REDIS_HOST env var is missing or unconfigured")

        r = redis.Redis(
            host=redis_host,
            port=6379,
            password=redis_auth,
            socket_timeout=3
        )
        r.ping()
        results["redis"] = "CONNECTED (Private VPC)"
    except Exception as e:
        results["redis"] = f"FAILED: {str(e)}"

    # 2. Test Cloud SQL (PostgreSQL)
    try:
        # Replace '10.x.x.x' with the IP from 'gcloud sql instances describe'
        db_host = os.getenv("DB_HOST", "10.x.x.x") 
        db_pass = os.getenv("DB_PASSWORD", "YOUR_SECRET_MANAGER_PASSWORD")
        
        conn = psycopg2.connect(
            dbname="support_hub_db",
            user="postgres_admin",
            password=db_pass,
            host=db_host,
            connect_timeout=3
        )
        conn.close()
        results["cloud_sql"] = "CONNECTED (Private VPC)"
    except Exception as e:
        results["cloud_sql"] = f"FAILED: {str(e)}"

    # 3. Test Firestore Native Mode
    try:
        db = firestore.Client(project="confident-abode-496716-f3")
        doc_ref = db.collection("health_check").document("status")
        doc_ref.set({"tested_at": "ok"})
        results["firestore"] = "CONNECTED"
    except Exception as e:
        results["firestore"] = f"FAILED: {str(e)}"

    return results
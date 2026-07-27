import json
import vertexai
from vertexai.generative_models import GenerativeModel

def analyze_ticket_with_gemini(ticket_text: str, project_id: str, region: str) -> dict:
    vertexai.init(project=project_id, location=region)
    model = GenerativeModel("gemini-2.5-flash")

    prompt = f"""
    Analyze the following support ticket text:
    "{ticket_text}"

    Return ONLY a raw valid JSON object (no markdown formatting, no code blocks) with fields:
    - category: One of [Billing, Technical, Account, Feature Request]
    - sentiment: One of [Positive, Neutral, Negative]
    - priority: One of [Low, Medium, High, Urgent]
    - summary: A short 10-20 word summary
    """

    response = model.generate_content(prompt)
    clean_json = response.text.replace("```json", "").replace("```", "").strip()
    return json.loads(clean_json)
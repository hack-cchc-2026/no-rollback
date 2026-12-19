from fastapi import FastAPI

from obravision.api.routes import health

app = FastAPI(title="ObraVision API", version="0.1.0")
app.include_router(health.router)

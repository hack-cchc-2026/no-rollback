from fastapi import FastAPI

from obravision.api.routes import events, health, incidents, inspections, observations, photos, reports, summaries

app = FastAPI(title="ObraVision API", version="0.1.0")
app.include_router(health.router)
app.include_router(inspections.router)
app.include_router(incidents.router)
app.include_router(observations.router)
app.include_router(photos.router)
app.include_router(reports.router)
app.include_router(summaries.router)
app.include_router(events.router)

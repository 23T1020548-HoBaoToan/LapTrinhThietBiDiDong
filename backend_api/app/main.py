from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from .database import Base, engine
from .routers import auth_router, subject_router, task_router

Base.metadata.create_all(bind=engine)

app = FastAPI(title="Task & Study Manager API")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(auth_router.router, prefix="/auth", tags=["Auth"])
app.include_router(subject_router.router, prefix="/subjects", tags=["Subjects"])
app.include_router(task_router.router, prefix="/tasks", tags=["Tasks"])
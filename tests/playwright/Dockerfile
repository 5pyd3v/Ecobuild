FROM mcr.microsoft.com/playwright/python:v1.55.0-noble
WORKDIR /tests
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY test_ui.py ./
ENV HOME=/tmp PYTHONDONTWRITEBYTECODE=1
CMD ["pytest", "-v", "-p", "no:cacheprovider", "--output=/reports/artifacts", "--junitxml=/reports/playwright-junit.xml"]

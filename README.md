# Olist E-commerce Delivery Performance Analysis

## Project Overview

This project analyzes delivery performance in the Brazilian e-commerce marketplace Olist. Using SQL and Python, the analysis explores delivery times, late deliveries, delivery delays, and monthly performance trends.

The main objective is to identify patterns in delivery performance, measure the extent of delays, and generate insights that can support better operational and business decisions.

## Tools & Technologies

- **PostgreSQL** – Data querying, data cleaning, aggregations, CTEs, window functions, and analytical views.
- **Python** – Data analysis and validation using Pandas, NumPy, and Matplotlib.
- **Jupyter Notebook** – Exploratory data analysis and visualization.
- **Power BI** – Dashboard development and business reporting.

## Dataset

The project uses the Brazilian E-Commerce Public Dataset by Olist, available on Kaggle.

[Olist Brazilian E-Commerce Dataset](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce)

The dataset contains information about orders, customers, sellers, payments, products, and delivery dates.

The analysis focuses primarily on order purchase dates, actual delivery dates, and estimated delivery dates.

## Key Business Questions

1. What is the overall delivery performance?
2. How long does it typically take for orders to be delivered?
3. What proportion of completed orders arrive late?
4. How severe are delivery delays?
5. How does delivery performance vary across months and years?
6. Are there periods with particularly high late-delivery rates?

## Analysis & Methodology

### SQL Analysis

The SQL analysis includes:

- Data exploration and quality checks.
- Identification of duplicate order records and missing delivery dates.
- Calculation of actual delivery duration and delivery delays.
- Classification of early, on-time, and late deliveries.
- Analysis of severe delays exceeding 30 days.
- Monthly and yearly delivery performance analysis.
- Aggregations and window functions for comparative analysis.
- Creation of a final analytical view for Power BI reporting.

### Python Analysis

The Python analysis includes:

- Data loading and inspection using Pandas.
- Data cleaning and validation.
- Calculation of delivery duration and delay metrics.
- Analysis of delivery performance distributions.
- Identification of significantly delayed orders.
- Monthly and yearly trend analysis.
- Data visualization using Matplotlib.

## Key Findings

- The dataset contains **99,441 orders**, of which **96,476** had both actual and estimated delivery dates available.
- Average actual delivery duration was approximately **12.56 days**.
- **6,535 completed orders** were delivered late, representing approximately **6.77%** of orders with complete delivery dates.
- The average delay among late orders was approximately **10.62 days**.
- **345 orders** experienced severe delays exceeding 30 calendar days.
- March 2018 recorded the highest monthly late-delivery rate in the 2018 purchase-month analysis, at approximately **18.96%**.

*Late-delivery calculations are based on calendar dates, comparing the actual delivery date with the estimated delivery date.*

## Project Structure

```text
olist-ecommerce-delivery-analysis/
│
├── 01_olist_delivery_analysis.ipynb
├── olist_delivery_analysis.sql
├── olist_delivery_performance_dashboard.pbix
└── README.md
```

## Project Status

- [x] SQL analysis
- [x] Python analysis
- [x] Data validation
- [x] Key findings identified
- [x] Power BI dashboard documentation and final presentation
      
## Power BI Dashboard

The interactive dashboard was developed in Power BI to explore delivery performance, late delivery trends, and delay categories.

[Download the Power BI Dashboard](olist_delivery_performance_dashboard.pbix)

To view the dashboard, download the `.pbix` file and open it using Power BI Desktop.

### Dashboard Preview

![Olist Delivery Performance Dashboard](olist_delivery_dashboard.png)
## Author

Aspiring Data Analyst | Mathematics & Statistics | SQL | Python | Power BI

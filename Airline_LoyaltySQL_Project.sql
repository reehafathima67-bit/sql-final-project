
-- SQL MAIN PROJECT: Airline Customer Loyalty Analysis
-- Source files:
-- 1. Calendar.csv
-- 2. Customer Flight Activity.csv
-- 3. Customer Loyalty History.csv

CREATE DATABASE airline_loyalty_project;
USE airline_loyalty_project;

CREATE TABLE stg_calendar (
    `Date` DATE,
    `Start of Year` DATE,
    `Start of Quarter` DATE,
    `Start of Month` DATE
);
SELECT count(*) AS Total_rows from stg_calendar;

CREATE TABLE stg_customer_flight_activity (
    `Loyalty Number` INT,
    `Year` INT,
    `Month` INT,
    `Total Flights` INT,
    `Distance` INT,
    `Points Accumulated` DECIMAL(12,2),
    `Points Redeemed` INT,
    `Dollar Cost Points Redeemed` INT
);
SELECT COUNT(*) AS Total_rows FROM stg_customer_flight_activity;

CREATE TABLE stg_customer_loyalty_history (
    `Loyalty Number` INT,
    `Country` VARCHAR(100),
    `Province` VARCHAR(100),
    `City` VARCHAR(100),
    `Postal Code` VARCHAR(20),
    `Gender` VARCHAR(20),
    `Education` VARCHAR(50),
    `Salary` DECIMAL(12,2),
    `Marital Status` VARCHAR(30),
    `Loyalty Card` VARCHAR(30),
    `CLV` DECIMAL(12,2),
    `Enrollment Type` VARCHAR(50),
    `Enrollment Year` INT,
    `Enrollment Month` INT,
    `Cancellation Year` INT NULL,
    `Cancellation Month` INT NULL
);
SELECT COUNT(*) AS rows_after_insert FROM stg_customer_loyalty_history;


-- =========================================================
SELECT COUNT(*) AS calendar_rows FROM stg_calendar;
SELECT COUNT(*) AS flight_activity_rows FROM stg_customer_flight_activity;
SELECT COUNT(*) AS loyalty_history_rows FROM stg_customer_loyalty_history;
-- =========================================================

-- Find duplicate flight activity records.
SELECT `Loyalty Number`, `Year`, `Month`, COUNT(*) AS duplicate_count
FROM stg_customer_flight_activity
GROUP BY `Loyalty Number`, `Year`, `Month`
HAVING COUNT(*) > 1;

-- Check missing salary values.
SELECT COUNT(*) AS missing_salary_rows
FROM stg_customer_loyalty_history
WHERE Salary IS NULL;

-- Check missing cancellation values. These can mean the customer has not cancelled.
SELECT COUNT(*) AS active_customer_rows
FROM stg_customer_loyalty_history
WHERE `Cancellation Year` IS NULL;


-- 3. FINAL TABLES

CREATE TABLE dim_customer (
    `Loyalty Number` INT PRIMARY KEY,
    Country VARCHAR(100) NOT NULL,
    Province VARCHAR(100),
    City VARCHAR(100),
    `Postal Code` VARCHAR(20),
    Gender VARCHAR(20),
    Education VARCHAR(50),
    Salary DECIMAL(12,2),
    `Marital Status` VARCHAR(30),
    `Loyalty Card` VARCHAR(30),
    CLV DECIMAL(12,2),
    `Enrollment Type` VARCHAR(50),
    `Enrollment Year` INT,
    `Enrollment Month` INT,
    `Cancellation Year` INT NULL,
    `Cancellation Month` INT NULL
);

CREATE TABLE dim_calendar (
    `Date` DATE PRIMARY KEY,
    `Start of Year` DATE,
    `Start of Quarter` DATE,
    `Start of Month` DATE
);

-- One row per year/month. This lets flight activity link to the calendar
CREATE TABLE dim_calendar_month (
    `Year` INT NOT NULL,
    `Month` INT NOT NULL,
    `Start of Month` DATE NOT NULL,
    PRIMARY KEY (`Year`, `Month`)
);

CREATE TABLE fact_flight_activity (
    `Loyalty Number` INT NOT NULL,
    `Year` INT NOT NULL,
    `Month` INT NOT NULL,
    `Total Flights` INT NOT NULL,
    `Distance` INT NOT NULL,
    `Points Accumulated` DECIMAL(12,2) NOT NULL,
    `Points Redeemed` INT NOT NULL,
    `Dollar Cost Points Redeemed` INT NOT NULL,
    PRIMARY KEY (`Loyalty Number`, `Year`, `Month`),
    FOREIGN KEY (`Loyalty Number`) REFERENCES dim_customer(`Loyalty Number`),
    FOREIGN KEY (`Year`, `Month`) REFERENCES dim_calendar_month(`Year`, `Month`)
);

-- 4. DATA CLEANING AND LOADING
-- Remove duplicate dates from the calendar staging table by loading distinct rows.

INSERT IGNORE INTO dim_calendar
SELECT DISTINCT `Date`, `Start of Year`, `Start of Quarter`, `Start of Month`
FROM stg_calendar
WHERE `Date` IS NOT NULL;
select * from dim_calendar;

-- Keep one customer record for each Loyalty Number.
-- The source loyalty history file has one row per Loyalty Number.
INSERT IGNORE INTO dim_customer
SELECT
    `Loyalty Number`,
    TRIM(Country),
    TRIM(Province),
    TRIM(City),
    TRIM(`Postal Code`),
    TRIM(Gender),
    TRIM(Education),
    Salary,
    TRIM(`Marital Status`),
    TRIM(`Loyalty Card`),
    CLV,
    TRIM(`Enrollment Type`),
    `Enrollment Year`,
    `Enrollment Month`,
    `Cancellation Year`,
    `Cancellation Month`
FROM stg_customer_loyalty_history
WHERE `Loyalty Number` IS NOT NULL
  AND Country IS NOT NULL
  AND TRIM(Country) <> '';
  
  select*from dim_customer;
  
-- Create a unique calendar month list from the calendar table.
INSERT IGNORE INTO dim_calendar_month (`Year`, `Month`, `Start of Month`)
SELECT DISTINCT YEAR(`Date`), MONTH(`Date`), `Start of Month`
FROM dim_calendar
WHERE `Date` IS NOT NULL;
select*from dim_calendar_month;

-- Several staging rows share the same customer/year/month key.
-- Group them and SUM their measures so activity is consolidated without losing totals.
-- Rows with missing customer or month references will not satisfy the foreign keys.
INSERT IGNORE INTO fact_flight_activity
SELECT
    `Loyalty Number`,
    `Year`,
    `Month`,
    SUM(`Total Flights`),
    SUM(Distance),
    SUM(`Points Accumulated`),
    SUM(`Points Redeemed`),
    SUM(`Dollar Cost Points Redeemed`)
FROM stg_customer_flight_activity
WHERE `Loyalty Number` IS NOT NULL
  AND `Year` IS NOT NULL
  AND `Month` BETWEEN 1 AND 12
  AND `Total Flights` IS NOT NULL
  AND `Distance` IS NOT NULL
  AND `Points Accumulated` IS NOT NULL
  AND `Points Redeemed` IS NOT NULL
  AND `Dollar Cost Points Redeemed` IS NOT NULL
GROUP BY `Loyalty Number`, `Year`, `Month`;
select *from fact_flight_activity;
select year, sum('Points Accumulated') from fact_flight_activity group by year ;


SELECT COUNT(*) AS total_customers;
FROM dim_customer;
SELECT COUNT(DISTINCT `Loyalty Number`) AS unique_customers
FROM stg_customer_loyalty_history;
SELECT `Loyalty Number`,
    COUNT(*) AS duplicate_count
FROM stg_customer_loyalty_history
GROUP BY `Loyalty Number`
HAVING COUNT(*) > 1;
SELECT COUNT(*) AS final_customers
FROM dim_customer;
-- Salary is missing for some customers in the original source.
-- Keep these values as NULL because the source does not provide a reliable replacement.
-- Cancellation Year and Cancellation Month are NULL for customers who have not cancelled.

-- =========================================================
-- 5. CLEANING VALIDATION
-- =========================================================
SELECT * FROM dim_customer LIMIT 10;
SELECT * FROM dim_calendar_month LIMIT 10;
SELECT * FROM fact_flight_activity LIMIT 10;

SELECT COUNT(*) AS final_customers FROM dim_customer;
SELECT COUNT(*) AS final_calendar_dates FROM dim_calendar;
SELECT COUNT(*) AS final_calendar_months FROM dim_calendar_month;
SELECT COUNT(*) AS final_flight_activity_rows FROM fact_flight_activity;

-- Check duplicate activity keys after cleaning. Expected result: no rows.
SELECT `Loyalty Number`, `Year`, `Month`, COUNT(*) AS row_count
FROM fact_flight_activity
GROUP BY `Loyalty Number`, `Year`, `Month`
HAVING COUNT(*) > 1;

-- Check whether any activity record has no matching customer. Expected: zero.
SELECT COUNT(*) AS unmatched_customers
FROM fact_flight_activity f
LEFT JOIN dim_customer c
    ON f.`Loyalty Number` = c.`Loyalty Number`
WHERE c.`Loyalty Number` IS NULL;

-- =========================================================
-- 6. SQL BUSINESS QUERIES

-- =========================================================

-- Q1. How many customers are in the loyalty programme?
SELECT COUNT(*) AS total_customers
FROM dim_customer;

-- Q2. How many flight activity records are available?
SELECT COUNT(*) AS total_activity_records
FROM fact_flight_activity;

-- Q3. What is the total number of flights?
SELECT SUM(`Total Flights`) AS total_flights
FROM fact_flight_activity;

-- Q4. What is the total distance travelled by customers?
SELECT SUM(Distance) AS total_distance
FROM fact_flight_activity;

-- Q5. How many loyalty points were accumulated?
SELECT SUM(`Points Accumulated`) AS total_points_accumulated
FROM fact_flight_activity;

-- Q6. How many loyalty points were redeemed?
SELECT SUM(`Points Redeemed`) AS total_points_redeemed
FROM fact_flight_activity;

-- Q7. What is the total dollar cost of redeemed points?
SELECT SUM(`Dollar Cost Points Redeemed`) AS total_redemption_cost
FROM fact_flight_activity;

-- Q8. How many customers belong to each loyalty card level?
SELECT `Loyalty Card`, COUNT(*) AS customer_count
FROM dim_customer
GROUP BY `Loyalty Card`
ORDER BY customer_count DESC;

-- Q9. How many customers are there in each city?
SELECT City, COUNT(*) AS customer_count
FROM dim_customer
GROUP BY City
ORDER BY customer_count DESC;

-- Q10. What is the average Customer Lifetime Value?
SELECT ROUND(AVG(CLV), 2) AS average_clv
FROM dim_customer;

-- Q11. What is the average salary of customers?
SELECT ROUND(AVG(Salary), 2) AS average_salary
FROM dim_customer;

-- Q12. How many customers enrolled in each enrollment type?
SELECT `Enrollment Type`, COUNT(*) AS customer_count
FROM dim_customer
GROUP BY `Enrollment Type`
ORDER BY customer_count DESC;

-- Q13. How many customers have cancelled their membership?
SELECT COUNT(*) AS cancelled_customers
FROM dim_customer
WHERE `Cancellation Year` IS NOT NULL;

-- Q14. How many customers are still active?
SELECT COUNT(*) AS active_customers
FROM dim_customer
WHERE `Cancellation Year` IS NULL;

-- Q15. Which year had the highest total number of flights?
SELECT `Year`, SUM(`Total Flights`) AS total_flights
FROM fact_flight_activity
GROUP BY `Year`
ORDER BY total_flights DESC;

-- Q16. Which month had the highest total number of flights?
SELECT `Month`, SUM(`Total Flights`) AS total_flights
FROM fact_flight_activity
GROUP BY `Month`
ORDER BY total_flights DESC;

-- Q17. What is the total number of flights for each loyalty card level?
SELECT c.`Loyalty Card`, SUM(f.`Total Flights`) AS total_flights
FROM dim_customer c
INNER JOIN fact_flight_activity f
    ON c.`Loyalty Number` = f.`Loyalty Number`
GROUP BY c.`Loyalty Card`
ORDER BY total_flights DESC;

-- Q18. What is the total distance travelled by customers in each city?
SELECT c.City, SUM(f.Distance) AS total_distance
FROM dim_customer c
INNER JOIN fact_flight_activity f
    ON c.`Loyalty Number` = f.`Loyalty Number`
GROUP BY c.City
ORDER BY total_distance DESC;

-- Q19. Which customers have accumulated more than 10,000 points?
SELECT `Loyalty Number`, SUM(`Points Accumulated`) AS total_points
FROM fact_flight_activity
GROUP BY `Loyalty Number`
HAVING SUM(`Points Accumulated`) > 10000
ORDER BY total_points DESC;

-- Q20. Show customers with a CLV greater than 5,000.
SELECT `Loyalty Number`, City, `Loyalty Card`, CLV
FROM dim_customer
WHERE CLV > 5000
ORDER BY CLV DESC;

-- Q21. How many customers are there in each education category?
SELECT Education, COUNT(*) AS customer_count
FROM dim_customer
GROUP BY Education
ORDER BY customer_count DESC;

-- Q22. What is the average number of flights per activity record?
SELECT ROUND(AVG(`Total Flights`), 2) AS average_flights
FROM fact_flight_activity;

-- Q23. How many customers are in each gender category?
SELECT Gender, COUNT(*) AS customer_count
FROM dim_customer
GROUP BY Gender;

-- Q24. Which customers redeemed points?
SELECT `Loyalty Number`, SUM(`Points Redeemed`) AS points_redeemed
FROM fact_flight_activity
GROUP BY `Loyalty Number`
HAVING SUM(`Points Redeemed`) > 0
ORDER BY points_redeemed DESC;

-- Q25. Show yearly flight totals with the calendar month table.
SELECT f.`Year`, SUM(f.`Total Flights`) AS total_flights
FROM fact_flight_activity f
INNER JOIN dim_calendar_month m
    ON f.`Year` = m.`Year`
   AND f.`Month` = m.`Month`
GROUP BY f.`Year`
ORDER BY f.`Year`;

-- =========================================================
-- 7. BUSINESS INSIGHTS
-- =========================================================
-- 1. Compare total flights between 2017 and 2018.
-- 2. Identify the loyalty card level with the largest customer base.
-- 3. Identify cities with the highest customer counts.
-- 4. Compare points accumulated and points redeemed (used).
-- 5. Compare active and cancelled customer counts.
-- 6. Compare average CLV across loyalty card levels :

-- findings
-- •  10,000 customers analysed: 87% active, 13% cancelled
-- •  Nova is the biggest card group (56%); Star is the smallest (11%)
-- •  Toronto, Vancouver and Montreal have about 48% of customers
-- •  94% joined through Standard enrollment
-- •  Average CLV is 8,544.63 and average salary is 79,178.85
-- •  Flights: 17,826 in 2017 and 15,470 in 2018
-- •  June and July are the busiest months
-- •  662 customers redeemed points


SELECT `Loyalty Card`, ROUND(AVG(CLV), 2) AS average_clv
FROM dim_customer
GROUP BY `Loyalty Card`
ORDER BY average_clv DESC;

-- =========================================================
-- 8. RECOMMENDATIONS
-- =========================================================
-- 1. Review the benefits offered to lower-enrolment loyalty card groups.
-- 2. Encourage active customers to redeem points through relevant offers.
-- 3. Study cancellation patterns by loyalty card level and enrollment type.

-- =========================================================


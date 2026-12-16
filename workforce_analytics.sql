USE employees;

WITH cte_count AS (
    SELECT de.dept_no, t.title, COUNT(*) AS count_dept,
           RANK() OVER (PARTITION BY de.dept_no ORDER BY COUNT(*) DESC) AS highest_rank
    FROM titles t
    INNER JOIN dept_emp de ON de.emp_no = t.emp_no
    WHERE t.to_date = '9999-01-01' AND de.to_date = '9999-01-01'
    GROUP BY de.dept_no, t.title
)
SELECT cc.dept_no, d.dept_name, cc.title AS most_common_job_title, cc.count_dept
FROM cte_count cc
INNER JOIN departments d ON cc.dept_no = d.dept_no
WHERE cc.highest_rank = 1;


WITH stats AS (
    SELECT de.dept_no, d.dept_name, e.gender, e.emp_no, s.salary,
           AVG(s.salary) OVER (PARTITION BY de.dept_no, e.gender) AS group_avg_salary,
           DENSE_RANK() OVER (PARTITION BY de.dept_no, e.gender ORDER BY s.salary DESC) AS salary_rank
    FROM employees e
    INNER JOIN dept_emp de ON e.emp_no = de.emp_no AND de.to_date = '9999-01-01'
    INNER JOIN departments d ON de.dept_no = d.dept_no
    INNER JOIN salaries s ON e.emp_no = s.emp_no AND s.to_date = '9999-01-01'
)
SELECT dept_no, dept_name, gender, emp_no, salary,
       ROUND(group_avg_salary) AS group_avg_salary,
       ROUND(salary - group_avg_salary) AS variance_from_avg,
       salary_rank
FROM stats
WHERE salary_rank <= 5
ORDER BY dept_no, gender, salary_rank;


SELECT d.dept_name,
       COUNT(CASE WHEN e.gender = 'M' THEN 1 END) AS male_count,
       COUNT(CASE WHEN e.gender = 'F' THEN 1 END) AS female_count,
       COUNT(*) AS total_employees,
       ROUND(100.0 * COUNT(CASE WHEN e.gender = 'F' THEN 1 END) / COUNT(*), 1) AS female_pct
FROM employees e
INNER JOIN dept_emp de ON de.emp_no = e.emp_no AND de.to_date = '9999-01-01'
INNER JOIN departments d ON de.dept_no = d.dept_no
GROUP BY d.dept_no, d.dept_name
ORDER BY ABS(COUNT(CASE WHEN e.gender = 'F' THEN 1 END) * 1.0 / COUNT(*) - 0.5);


WITH ordered_salaries AS (
    SELECT 
        emp_no,
        salary,
        ROW_NUMBER() OVER (PARTITION BY emp_no ORDER BY from_date ASC) AS rn_first,
        ROW_NUMBER() OVER (PARTITION BY emp_no ORDER BY from_date DESC) AS rn_last
    FROM salaries
),
first_salaries AS (
    SELECT emp_no, salary AS starting_salary
    FROM ordered_salaries
    WHERE rn_first = 1
),
latest_salaries AS (
    SELECT emp_no, salary AS current_salary
    FROM ordered_salaries
    WHERE rn_last = 1
)
SELECT 
    f.emp_no,
    f.starting_salary,
    l.current_salary,
    ROUND(((l.current_salary - f.starting_salary) / f.starting_salary) * 100, 2) AS growth_percentage
FROM first_salaries f
JOIN latest_salaries l
ON f.emp_no = l.emp_no
ORDER BY growth_percentage DESC;


SELECT dm.emp_no AS manager_emp_no, d.dept_no, d.dept_name,
       COUNT(*) AS team_size,
       SUM(s.salary) AS total_salary_managed,
       ROUND(AVG(s.salary), 2) AS avg_salary_managed
FROM dept_manager dm
INNER JOIN departments d ON dm.dept_no = d.dept_no
INNER JOIN dept_emp de ON de.dept_no = d.dept_no AND de.to_date = '9999-01-01' AND de.emp_no <> dm.emp_no
INNER JOIN salaries s ON s.emp_no = de.emp_no AND s.to_date = '9999-01-01'
WHERE dm.to_date = '9999-01-01'
GROUP BY dm.emp_no, d.dept_no, d.dept_name
ORDER BY total_salary_managed DESC;


-- Step A: Establish the Real-Time Roster View
CREATE OR REPLACE VIEW view_current_emp_salaries AS
SELECT 
    e.emp_no,
    e.first_name,
    e.last_name,
    e.gender,
    d.dept_no,
    d.dept_name,
    s.salary
FROM employees e
INNER JOIN dept_emp de
ON e.emp_no = de.emp_no AND de.to_date = '9999-01-01'
INNER JOIN departments d
ON de.dept_no = d.dept_no
INNER JOIN salaries s
ON e.emp_no = s.emp_no AND s.to_date = '9999-01-01';

-- Step B: Automate Aggregate Generation Stored Routine
DELIMITER $$

CREATE PROCEDURE sp_get_department_summaries()
BEGIN
    SELECT 
        dept_no,
        dept_name,
        COUNT(emp_no) AS total_employees,
        SUM(salary) AS total_payroll,
        ROUND(AVG(salary), 2) AS average_salary
    FROM view_current_emp_salaries
    GROUP BY dept_no, dept_name
    ORDER BY average_salary DESC;
END $$

DELIMITER ;

SELECT * FROM view_current_emp_salaries LIMIT 10;
CALL sp_get_department_summaries();

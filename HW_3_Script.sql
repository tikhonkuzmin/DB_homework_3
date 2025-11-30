create table hw3_customer (
	 customer_id int	
	,first_name	varchar
	,last_name varchar
	,gender varchar
	,DOB date
	,job_title varchar
	,job_industry_category varchar	
	,wealth_segment varchar	
	,deceased_indicator varchar
	,owns_car varchar
	,address varchar	
	,postcode int
	,state varchar
	,country varchar
	,property_valuation varchar
);

create table hw3_product (
	product_id int
	,brand varchar
	,product_line varchar
	,product_class varchar
	,product_size varchar
	,list_price float
	,standard_cost float
);

create table hw3_orders (
	order_id int
	,customer_id int
	,order_date date
	,online_order bool
	,order_status varchar
);

create table hw3_order_items (
	order_item_id int
	,order_id int
	,product_id int
	,quantity int
	,item_list_price_at_sale float
	,item_standard_cost_at_sale float
);

create table hw3_product_cor as
 select *
 from (
  select *
   ,row_number() over(partition by product_id order by list_price desc) as rn
  from public.hw3_product)
 where rn = 1
 
--1. Вывести распределение (количество) клиентов по сферам деятельности, отсортировав результат по убыванию количества.
select count (customer_id), job_industry_category 
from public.hw3_customer
group by job_industry_category
order by count desc
 
 
--2. Найти общую сумму дохода (list_price*quantity) по всем подтвержденным заказам за каждый месяц по сферам деятельности клиентов. 
--	Отсортировать результат по году, месяцу и сфере деятельности.

select 
extract(year from o.order_date) as year,
extract(month from o.order_date) as month,
c.job_industry_category as job_industry_category,
round(sum (oi.item_list_price_at_sale * oi.quantity)::numeric, 2) as total_revenue
from public.hw3_orders o
join public.hw3_order_items oi on o.order_id = oi.order_id
join public.hw3_customer c on o.customer_id = c.customer_id
where o.order_status = 'Approved'
group by 
extract (year from o.order_date),
extract (month from o.order_date),
c.job_industry_category
order by
year,
month,
job_industry_category
 
--3. Вывести количество уникальных онлайн-заказов для всех брендов в рамках подтвержденных заказов клиентов из сферы IT. 
--	Включить бренды, у которых нет онлайн-заказов от IT-клиентов, — для них должно быть указано количество 0.

select 
	 p.brand
	,count (distinct o.order_id) as online_order_count
from public.hw3_product p
left join public.hw3_order_items oi on p.product_id = oi.product_id 
left join public.hw3_orders o on oi.order_id = o.order_id 
left join public.hw3_customer c on o.customer_id = c.customer_id 
	and c.job_industry_category = 'IT'
	and o.order_status = 'Approved'
	and o.online_order = true
group by p.brand 
order by p.brand 

--4. Найти по всем клиентам: сумму всех заказов (общего дохода), максимум, минимум и количество заказов, 
-- а также среднюю сумму заказа по каждому клиенту. Отсортировать результат по убыванию суммы всех заказов и количества заказов. 
-- Выполнить двумя способами: используя только GROUP BY и используя только оконные функции. Сравнить результат.

--group by
select c.customer_id,
	  sum (oi.item_list_price_at_sale * oi.quantity) as total_revenue
	 ,max (oi.item_list_price_at_sale * oi.quantity) as max_order_sum
	 ,min (oi.item_list_price_at_sale * oi.quantity) as min_order_sum
	 ,count (distinct o.order_id) as order_cnt
	 ,round (avg (oi.item_list_price_at_sale * oi.quantity)::numeric, 2) as avg_order_sum
from public.hw3_customer c
join public.hw3_orders o on c.customer_id = o.customer_id
join public.hw3_order_items oi on o.order_id = oi.order_id
group by 
c.customer_id
order by 
	 total_revenue desc
	,order_cnt desc

--partition
with order_sums as (
	select 
		 o.customer_id
		,o.order_id
		,sum(oi.quantity * oi.item_list_price_at_sale) as order_amount 
	from public.hw3_orders o
	join public.hw3_order_items oi on o.order_id = oi.order_id
	group by o.customer_id, o.order_id
)

select distinct customer_id,
	 sum(order_amount) over (partition by customer_id) as total_revenue
	,max(order_amount) over (partition by customer_id) as max_order_sum
	,min(order_amount) over (partition by customer_id) as min_order_sum
	,count(order_id) over (partition by customer_id) as orders_count
	,round(avg(order_amount) over (partition by customer_id)::numeric, 2) as avg_order_sum
from order_sums
order by total_revenue desc, orders_count desc

--5. Найти имена и фамилии клиентов с топ-3 минимальной и топ-3 максимальной суммой транзакций за весь период (учесть клиентов, 
--	у которых нет заказов, приняв их сумму транзакций за 0).
with customer_sum as (
	select 
		 c.customer_id
		,c.first_name
		,c.last_name
		,coalesce(sum(oi.quantity * oi.item_list_price_at_sale), 0) as total_amount
	from public.hw3_customer c
	left join public.hw3_orders o on o.customer_id = c.customer_id
	left join public.hw3_order_items oi on oi.order_id = o.order_id 
	group by c.customer_id, c.first_name, c.last_name
),

ranked as (
	select 
		 *
		,dense_rank() over (order by total_amount asc) as r_min
		,dense_rank() over (order by total_amount desc) as r_max
	from customer_sum
)

select 
	 first_name
	,last_name
	,total_amount
from ranked
where r_min <= 3 or r_max <=3
order by total_amount, last_name, first_name

--6. Вывести только вторые транзакции клиентов (если они есть) с помощью оконных функций. 
-- Если у клиента меньше двух транзакций, он не должен попасть в результат.

select t.*
from (
	select 
		o.*,
		row_number() over (partition by o.customer_id
		order by o.order_date
	  ) as rn
	from public.hw3_orders o
) as t
where t.rn = 2
 
--7. Вывести имена, фамилии и профессии клиентов, а также длительность максимального интервала (в днях) между двумя последовательными заказами. 
-- Исключить клиентов, у которых только один или меньше заказов.
with orders_with_prev as (
	select 
		 o.customer_id
		,o.order_id
		,o.order_date
		,lag(o.order_date) over (partition by o.customer_id
		order by o.order_date
		) as prev_order_date
	from public.hw3_orders o
),

gaps as (
	select 
		customer_id,
		extract(day from (order_date::timestamp - prev_order_date::timestamp)) as gap_days
	from orders_with_prev
	where prev_order_date is not null
),

max_gap_customer as (
	select 
		customer_id,
		max(gap_days) as max_gap_days
	from gaps
	group by customer_id
	having count (*) >= 1
)

select 
	 c.first_name
	,c.last_name
	,c.job_title
	,m.max_gap_days
from max_gap_customer as m
join public.hw3_customer c
	on c.customer_id = m.customer_id
 
--8. Найти топ-5 клиентов (по общему доходу) в каждом сегменте благосостояния (wealth_segment). 
-- Вывести имя, фамилию, сегмент и общий доход. Если в сегменте менее 5 клиентов, вывести всех.
with revenue_per_customer as (
	select
		 c.customer_id
		,c.first_name
		,c.last_name
		,c.wealth_segment
		,sum (oi.quantity * oi.item_list_price_at_sale) as total_revenue
	from public.hw3_customer c
	join public.hw3_orders o on o.customer_id = c.customer_id 
	join public.hw3_order_items oi on oi.order_id = o.order_id 
	group by 
		 c.customer_id
		,c.first_name
		,c.last_name 
		,c.wealth_segment 
),

ranked as (
	select 
		r.*,
		row_number() over (partition by r.wealth_segment
		order by r.total_revenue desc
		) as rn
		from revenue_per_customer r
)

select 
	 first_name
	,last_name
	,wealth_segment
	,total_revenue
from ranked
where rn <= 5
order by wealth_segment , total_revenue desc
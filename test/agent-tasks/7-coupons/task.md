# Coupons

A customer can use a coupon for an open order. Add this to the program:

- `struct Coupon` has the fields `code::String`, `percent::Int` and `last_day::Date`, in this order.
- `Shop` gets the new last field `coupons::Vector{Coupon}`. `make_sample_shop` makes one coupon: the code `SPRING`, 10 percent, and the last day
  2026-05-31. `make_large_shop` makes none.
- `Order` gets the new last field `coupon_percent::Int`. It is 0 for an order without a coupon.
- `use_coupon!(shop::Shop, number::Int, code::String)` puts the percent of a coupon into the order with this number. It ends with an error, and changes
  nothing, in four cases: the shop has no such coupon, the day of the order is after the last day of the coupon, the order is not open, or the order
  has a coupon already.
- `compute_total` takes the percent of the coupon off the sum of the net amount, the tax and the shipping. `compute_part` rounds this part.
- An invoice of an order with a coupon has the row `Coupon` before the row `Total`, with the part as an amount below zero. Without a coupon, the
  invoice stays the same.

Add tests for the coupons. Do not change the other tests.

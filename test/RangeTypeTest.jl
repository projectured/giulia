# The type of each range that the function `range` makes, and the sum of its items. Stock Julia runs the same calls.

load_helpers("RangeForms")

@testset "a range has the type and the items that stock Julia gives" begin
    @test compare_range_bodies([write_body("$call($form)") for form in RANGE_FORMS for call in ("typeof", "add_items")]) == []
end

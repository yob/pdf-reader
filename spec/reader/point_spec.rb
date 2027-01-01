# typed: false
# coding: utf-8

describe PDF::Reader::Point do
  it "is eql? to another point with the same coordinates" do
    expect(PDF::Reader::Point.new(1, 2)).to eql(PDF::Reader::Point.new(1, 2))
    expect(PDF::Reader::Point.new(1, 2)).to_not eql(PDF::Reader::Point.new(1, 3))
  end

  it "hashes equal points equally so they deduplicate" do
    points = [PDF::Reader::Point.new(1, 2), PDF::Reader::Point.new(1, 2)]

    expect(points.uniq.size).to eq(1)
    expect({ PDF::Reader::Point.new(1, 2) => :a }[PDF::Reader::Point.new(1, 2)]).to eq(:a)
  end
end

describe PDF::Reader::Rectangle do
  it "hashes equal rectangles equally so they deduplicate" do
    rectangles = [PDF::Reader::Rectangle.new(0, 0, 1, 1), PDF::Reader::Rectangle.new(0, 0, 1, 1)]

    expect(rectangles.uniq.size).to eq(1)
    expect(PDF::Reader::Rectangle.new(0, 0, 1, 1)).to_not eql(PDF::Reader::Rectangle.new(0, 0, 2, 1))
  end
end

describe PDF::Reader::Destination do
  it "hashes equal destinations equally so they deduplicate" do
    destinations = [
      PDF::Reader::Destination.new(1, :Fit, nil, nil),
      PDF::Reader::Destination.new(1, :Fit, nil, nil),
    ]

    expect(destinations.uniq.size).to eq(1)
    expect(PDF::Reader::Destination.new(1, :Fit, nil, nil)).to_not(
      eql(PDF::Reader::Destination.new(2, :Fit, nil, nil))
    )
  end
end

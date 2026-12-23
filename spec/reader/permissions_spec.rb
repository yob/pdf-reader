# typed: false
# coding: utf-8

describe PDF::Reader::Permissions do
  context "with no flags" do
    it "allows everything" do
      expect(PDF::Reader::Permissions.new(nil, nil)).to have_attributes(
        :print? => true, :print_high_quality? => true, :modify? => true,
        :copy? => true, :annotate? => true, :fill_forms? => true,
        :extract_for_accessibility? => true, :assemble? => true
      )
    end
  end

  context "with revision 3 flags" do
    # Bits 4, 6, 9 and 11 set, plus the reserved bits 7, 8 and 13 to 32
    let(:flags) { 0b1111_1111_1111_1111_1111_0101_1110_1000 }

    it "reads each permission from its own bit" do
      expect(PDF::Reader::Permissions.new(flags, 3)).to have_attributes(
        :print? => false, :print_high_quality? => false, :modify? => true,
        :copy? => false, :annotate? => true, :fill_forms? => true,
        :extract_for_accessibility? => false, :assemble? => true
      )
    end

    it "reads the same permissions when the flags are stored signed" do
      expect(PDF::Reader::Permissions.new(flags - 2**32, 3)).to have_attributes(
        :print? => false, :print_high_quality? => false, :modify? => true,
        :copy? => false, :annotate? => true, :fill_forms? => true,
        :extract_for_accessibility? => false, :assemble? => true
      )
    end
  end

  context "with revision 2 flags" do
    it "ignores bits 9 to 12 and uses the older bits that cover the same things" do
      # Bits 3 and 5 set, bits 4 and 6 clear, bits 9 to 12 set
      flags = 0b1111_1101_0100

      expect(PDF::Reader::Permissions.new(flags, 2)).to have_attributes(
        :print? => true, :print_high_quality? => true, :modify? => false,
        :copy? => true, :annotate? => false, :fill_forms? => false,
        :extract_for_accessibility? => true, :assemble? => false
      )
    end
  end
end

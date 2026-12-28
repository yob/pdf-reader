# typed: false
# coding: utf-8

describe PDF::Reader::FormXObject do
  describe "#initialize" do
    context "when the xobject is missing" do
      let(:page) { double(objects: PDF::Reader::ObjectHash.new(pdf_spec_file("cairo-basic"))) }

      it "raises MalformedPDFError" do
        expect {
          PDF::Reader::FormXObject.new(page, nil)
        }.to raise_error(PDF::Reader::MalformedPDFError, "Form XObject must be a stream")
      end
    end
  end
end

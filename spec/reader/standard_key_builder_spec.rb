# typed: false
# coding: utf-8

describe PDF::Reader::StandardKeyBuilder do
  describe "#key" do
    context "with passwords that have accented letters" do
      # from a file encrypted with the user password pässwörd and owner password öwner
      let(:builder) {
        PDF::Reader::StandardKeyBuilder.new(
          key_length: 40,
          revision: 2,
          owner_key: [
            "b8e47249c07c97cf065186aaf1a26c7148d81d7e60084d38db3a01ac006399d4"
          ].pack("H*"),
          user_key: [
            "2457070b46c070b2a08a2f4146f890b02735b2ad3e63aa600603369a1b7f58e1"
          ].pack("H*"),
          permissions: -4,
          file_id: ["96d0bd8d4770ea8f21d868da5fa390a5"].pack("H*"),
        )
      }
      let(:expected) { ["3259f861c1"].pack("H*") }

      it "returns the key for the user password" do
        expect(builder.key("pässwörd")).to eql(expected)
      end

      it "returns the key for the owner password" do
        expect(builder.key("öwner")).to eql(expected)
      end

      it "raises an exception for the wrong password" do
        expect { builder.key("wröng") }.to raise_error(
          PDF::Reader::EncryptedPDFError, "Invalid password (wröng)"
        )
      end
    end

    context "with accented passwords that were encrypted as UTF-8 bytes" do
      # from a file encrypted with the UTF-8 bytes of the user password pässwörd and owner
      # password öwnér, as Ghostscript and pypdf do
      let(:builder) {
        PDF::Reader::StandardKeyBuilder.new(
          key_length: 128,
          revision: 3,
          owner_key: [
            "ae9dcdf0a304b782d17b04448b845c1d3367f09f6f9af2d45ce3d6ed35f66584"
          ].pack("H*"),
          user_key: [
            "25ad1e67dc343fe99f622837c427bf0d0122456a91bae5134273a6db134c87c4"
          ].pack("H*"),
          permissions: -4,
          file_id: ["837f777419ea83f816b784a541956b43"].pack("H*"),
        )
      }
      let(:expected) { ["db9bd85c1ba23dad9545d4370d8b13be"].pack("H*") }

      it "returns the key for the user password" do
        expect(builder.key("pässwörd")).to eql(expected)
      end

      it "returns the key for the owner password" do
        expect(builder.key("öwnér")).to eql(expected)
      end
    end
  end
end

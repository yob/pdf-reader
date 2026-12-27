# typed: false
# coding: utf-8

describe PDF::Reader::KeyBuilderV5 do
  describe "#key" do
    context "with passwords that have accented letters" do
      # from a file that qpdf encrypted with the user password pässwörd and owner password öwner
      let(:builder) {
        PDF::Reader::KeyBuilderV5.new(
          owner_key: [
            "a00fd4706c610aaa512680dd1aa87d5e3af7c6bc6ff2aa6170e10b1892ef1f5f" \
            "b09633152d8c4394b61723ff83cd653d"
          ].pack("H*"),
          user_key: [
            "5ce1850d7871a3c56d50e22024ea5ba38acae2dc5f78d9120480faef042e4eea" \
            "0be359f5b7745c7a4a4e48860facd454"
          ].pack("H*"),
          owner_encryption_key: [
            "57998ca22a828afaf6ae5b6871b1da2b863a2551eb98bc48a9038aa610694d8b"
          ].pack("H*"),
          user_encryption_key: [
            "bf32f53f68aff764644eca1dd5280d41c40d5d2643af193b7ab12959f8ad3913"
          ].pack("H*"),
        )
      }
      let(:expected) {
        ["bbfc756e3a91acebf6aa2471ac53316a46634f8cf1cee4a1d74517c6b2234269"].pack("H*")
      }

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
  end
end
